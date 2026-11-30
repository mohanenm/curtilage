# frozen_string_literal: true

module Curtilage
  # sidewalks: :out. Premises stop at the sidewalk along a public road
  # instead of the kerb, for uses where the public pavement isn't the
  # site's. A sidewalk is a footpath Overture marks as one, or any footway
  # running beside a public road (Geofabrik's free shapefiles don't mark
  # them): most of its length SIDEWALK_GAP_M from the road, keeping about
  # the same distance, and no further out than the kerb plus SIDEWALK_KERB_M
  # (a path along a store front set back from the street is the site's
  # walkway, not the public sidewalk).
  module Generator
    SIDEWALKS = %i[keep out].freeze
    SIDEWALK_GAP_M = (2.0..20.0) # a footway this far from a public road's centreline runs beside it
    SIDEWALK_ALONG = 0.7         # ... for at least this share of its points
    SIDEWALK_HALF_M = 1          # premises stop this far short of a sidewalk's centreline
    SIDEWALK_KERB_M = 5          # a sidewalk lies within this of the road's kerb (its half width by class)
    SIDEWALK_WALL_M = 1          # the trim stays this far off the building's wall: OSM walls sit a little off
    SIDEWALK_DEPTH_M = 10        # a cut reaching further in than this isn't taking the strip by the kerb
    SIDEWALK_PIECE_M = 40        # paths are judged in pieces about this long, however a source cuts its lines

    module_function

    # Other businesses' lots, then (sidewalks: :out) the sidewalk.
    def stop_at_edges(poly, site, lots)
      features, target, opts, log = site.to_a
      poly = keep_off_other_lots(poly, features, target, lots + parcel_lots(features, target, opts), log)
      opts[:sidewalks] == :out ? trim_at_sidewalks(poly, features, target, opts, log) : poly
    end

    # The sidewalks among the footpaths; with target, only those within
    # ROAD_REACH_M of its building (the only ones that can trim it).
    def sidewalks(features, target = nil)
      walks = features.footways
      walks = walks.select { |w| Geometry.bounds_near?(Geometry.bounds(w.xy), target.bounds, ROAD_REACH_M) } if target
      return [] if walks.empty? || features.public_roads.empty?

      index = street_index(features, SIDEWALK_GAP_M.end)
      walks.flat_map { |walk| pieces(walk) }.select { |piece| beside_road?(piece, index) }
    end

    # The path in equal pieces of at most SIDEWALK_PIECE_M. Overture joins
    # footpaths into long segments that turn off the street; judged whole,
    # those failed where OSM's shorter ways passed.
    def pieces(walk)
      lengths = walk.xy.each_cons(2).map { |a, b| Geometry.distance(a, b) }
      n = (lengths.sum / SIDEWALK_PIECE_M).ceil
      return [walk] if n <= 1

      cut_line(walk.xy, lengths, lengths.sum / n, n).map { |xy| Features::Line.new(**walk.to_h, xy: xy) }
    end

    # The line in count parts, each step long (lengths: its segments').
    def cut_line(xy, lengths, step, count)
      parts = [[xy.first]]
      walked = 0.0
      xy.each_cons(2).zip(lengths) do |(a, b), d|
        at = 0.0
        while parts.size < count && walked + d - at >= step
          at += step - walked
          parts.last << Geometry.lerp(a, b, at / d)
          parts << [parts.last.last]
          walked = 0.0
        end
        parts.last << b
        walked += d - at
      end
      parts
    end

    # Most of the path's points beside a public road, and the distance
    # varying little (a path crossing the road or heading away isn't one).
    def beside_road?(walk, index)
      gaps = walk.xy.each_cons(2).flat_map { |a, b| samples(a, b) }.filter_map do |p|
        near = street_near(index, p, SIDEWALK_GAP_M.end)
        near[2] if near && SIDEWALK_GAP_M.cover?(near[2]) && near[2] <= kerb_reach(near[0])
      end
      sampled = walk.xy.each_cons(2).sum { |a, b| samples(a, b).size }
      gaps.size >= SIDEWALK_ALONG * sampled && gaps.size >= 3 && gaps.max - gaps.min <= 6
    end

    def kerb_reach(road) = ROAD_HALF_WIDTH_M.fetch(road.highway, ROAD_HALF_WIDTH_M["link"]) + SIDEWALK_KERB_M

    # Each sidewalk stretch beside the building, nearest first, trims like a
    # road: SIDEWALK_HALF_M short of its line, SIDEWALK_WALL_M off the
    # building's wall, never past the pin. A cut reaching more than
    # SIDEWALK_DEPTH_M in (a path curving off, a lot running past the
    # street's line) would take the lot, not the strip by the kerb: skipped.
    def trim_at_sidewalks(poly, features, target, opts, log)
      stretches = sidewalks(features, target).flat_map { |walk| road_runs(walk, target).map { |run| [walk, run] } }
      stretches.sort_by { |_, run| run.map { |p| Geometry.distance_to_edges(target.hull, p) }.min }.each do |walk, run|
        trimmed = sidewalk_cut(poly, run, target, opts)
        next if trimmed.nil? || too_deep?(poly, trimmed, walk, log)

        areas = { area_before_m2: m2(poly), area_after_m2: m2(trimmed) }
        log.note("stopped at the sidewalk along the street (path #{walk.id})",
                 step: "trim_sidewalk", rule: "sidewalks", features: [walk.id], **areas)
        poly = trimmed
      end
      poly
    end

    # The premises cut at one stretch, or nil where it doesn't reach them.
    def sidewalk_cut(poly, run, target, opts)
      reaches = run.any? { |p| Geometry.contains?(poly, p) || Geometry.distance_to_edges(poly, p) < SIDEWALK_HALF_M }
      return nil unless reaches

      trimmed, = trim_along(poly, fit_direction(run, target), target, SIDEWALK_HALF_M,
                            [SIDEWALK_WALL_M, opts[:pin_clearance_m]])
      trimmed unless trimmed.nil? || trimmed.equal?(poly) || trimmed.size < 3
    end

    # The furthest corner cut off, from what's left.
    def too_deep?(poly, trimmed, walk, log)
      depth = poly.reject { |p| Geometry.contains?(trimmed, p) }.map { |p| Geometry.distance_to_edges(trimmed, p) }.max
      return false unless depth && depth > SIDEWALK_DEPTH_M

      log.note("kept the ground by path #{walk.id}: stopping at it would cut #{depth.round} m into the lot",
               step: "keep_sidewalk", rule: "sidewalks", features: [walk.id])
      true
    end
  end
end
