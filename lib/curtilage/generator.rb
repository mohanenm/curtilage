# frozen_string_literal: true

module Curtilage
  # Proposes a premises polygon for a pin from the OSM features around it.
  #
  # Methods are pure functions of (pin, features, options). Each returns a
  # Result with the premises ring ([lng, lat], closed), the store zone (the
  # building's own outline, always inside the premises), a step-by-step
  # explanation, review flags and the validation result. Premises are convex,
  # which keeps clipping simple and matches hand-drawn premises
  # (near-rectangles that line up with the building).
  #
  # The lot steps live in generator_lot.rb and the store zone in
  # generator_store.rb; they reopen this module.
  #
  # Compared against hand-drawn premises, grow_trim was the best method and
  # building the best fallback.
  module Generator
    # Kept so code written against 0.2 (Curtilage::Generator::Result) works.
    Result = Curtilage::Result

    # What the parking steps need about the site being generated.
    # shared: the lots own_parking found shared with several buildings.
    Site = Struct.new(:features, :target, :opts, :log, :shared)

    # Notes explain each step; flags are reasons a person should look first.
    # access: where driveways taken into the premises meet the street.
    # notes: the explanation in words; steps: the same, one record per note
    # (Result#steps): { step:, text:, rule:, features:, distance_m:,
    # area_before_m2:, area_after_m2:, flag: }, unknown fields left out.
    Log = Struct.new(:notes, :flags, :access, :steps) do
      def note(text, step: "note", **fields)
        notes << text
        self.steps ||= []
        steps << { step: step, text: text, **fields }.compact
      end

      # Where a driveway (id) meets a street (a Features::Line), in metres.
      def access_point(xy, street, driveway) = (self.access ||= []) << { xy: xy, street: street, driveway: driveway }

      def flag(name, text, **)
        flags << name unless flags.include?(name)
        note(text, flag: name, **)
      end
    end

    # The methods generate accepts, and the order propose falls back through.
    # Kept apart on purpose: a method can be offered without being a fallback.
    METHODS = %i[grow_trim building].freeze
    CHAIN = %i[grow_trim building].freeze

    PUBLIC_HIGHWAYS = %w[
      motorway trunk primary secondary tertiary unclassified residential
      motorway_link trunk_link primary_link secondary_link tertiary_link
    ].freeze

    # About half a carriageway by road class, so premises stop near the kerb
    # rather than mid-street. The shapefiles carry no width or lane count.
    # Measured on the public benchmark's labels (the kerb lies between the
    # carriageway points and the pavement points), then set halfway back
    # toward the wider older figures: OSM centrelines are often a metre or
    # two off the true centre, and premises must not reach into the road.
    ROAD_HALF_WIDTH_M = {
      "motorway" => 12, "trunk" => 8.5, "primary" => 7.5, "secondary" => 7, "tertiary" => 6,
      "unclassified" => 5, "residential" => 4.5, "link" => 5,
      # Railways: the track bed plus clearance to the lineside fence.
      "rail" => 5, "light_rail" => 4, "subway" => 4, "narrow_gauge" => 3
    }.freeze

    # A pin on a canopy means the building this close to it (see
    # shop_by_canopy).
    CANOPY_SHOP_M = 15

    # A driveway reaches a public road when it comes this close to one.
    ENTRANCE_MAX_M = 15
    # How far beyond the lot a driveway is followed toward the street.
    ENTRANCE_REACH_M = 25

    # Building types (OSM building=*) that are homes: the lot never takes
    # their yards (see home? and behind_home?).
    HOUSE_TYPES = %w[house detached residential semidetached_house terrace bungalow static_caravan cabin
                     apartments].freeze
    # Structures that are part of a site's lot when next to its building:
    # parking garages, carports and canopies (drive-throughs, fuel pumps).
    LOT_TYPES = %w[parking carport roof].freeze

    DEFAULTS = {
      building_max_distance_m: 30,   # use the nearest building only this close
      large_building_m2: 5_000,      # flag: likely shared (strip mall, multi-tenant)
      large_building_note_m2: 1_500, # explanation only, no flag: may be shared
      pin_clearance_m: 5,            # keep this much room around the pin
      building_clearance_m: 3,       # road trims stop at least this far from the building
      grow_m: 30,                    # grow_trim: how far to grow before trimming
      road_offset_m: nil,            # trim this far short of road centrelines; nil: by road class
      neighbour_min_area_m2: 40,     # grow_trim: smaller buildings (sheds) don't bound a lot
      neighbour_gap_m: 3,            # grow_trim: strip left to a neighbouring building (nil: halfway)
      neighbour_strip_min_area_m2: 0, # grow_trim: smaller neighbours are split halfway
      house_max_m2: 250,             # an untyped building smaller than this, among others, may be a home
      house_street_m: 25,            # ... when two more small buildings are this close
      parking_reach_m: 20,           # grow_trim: parking this close (an aisle and a walkway) is its lot
      shared_lot_buildings: 3,       # grow_trim: a lot touching this many other buildings is shared
      aisle_m: 9,                    # grow_trim: this much either side of service roads by the building is parking
      centre_max_m2: 50_000,         # scope: :centre: a bigger centre keeps the site's share (flag large_centre)
      lot_share_reach_m: 5,          # grow_trim: another building this close to a lot (across a walkway) shares it
      small_building_m2: 50,         # flag: a building this small may be a kiosk or shed, not the site
      parking_max_extent_m: 60,      # grow_trim: claim parking at most this far from the building
      building_margin_m: 20,         # building: margin around its rectangle
      max_vertices: 10,              # the premises are simplified to at most this many corners
      store_zone: true,              # also return the building's outline as the store zone
      max_store_vertices: 20,        # the store outline is simplified to at most this many corners
      buildings: :osm,               # :osm, :osm_or_ml (ML only when no OSM building is in reach), :osm_filled or :ml
      scope: :site,                  # :site, or :centre (the whole shopping centre when on a shared lot)
      validation: {},                # limits for Validation.check, e.g. { max_area_error_m2: 300_000 }
      precision: 7,                  # decimal places in output coordinates (7: about 1 cm)
      approach_m: nil,               # also an approach zone: the premises grown this much (nil: none)
      pickup_m: nil,                 # also a pickup zone: mapped parking this close to the building (nil: none)
      snap_m: nil,                   # move a pin that's off any building onto the nearest within this (nil: don't)
      unit_m: nil,                   # store zone of a large building: this much frontage round the pin (nil: all)
      entrances: :near,              # :near, or :all (follow driveways to every entrance; premises not convex)
      sidewalks: :keep,              # :keep (premises reach the kerb), or :out (they stop at the sidewalk)
      parcel_mode: :clip,            # with parcels: :clip, or :grow (also take in the paving inside the site's parcels)
      shared_checks: false,          # mark large and shared buildings as estimates (flags, confidence, explanation)
    }.freeze

    BUILDING_SOURCES = %i[osm osm_or_ml osm_filled ml].freeze
    SCOPES = %i[site centre].freeze

    # Allowed values for the numeric options: [min, max, whole number?].
    # Out-of-range values would make no sense (a negative distance) or make
    # the rules run on a city block.
    DISTANCE = [0, 1_000, false].freeze
    AREA = [0, 10_000_000, false].freeze
    RANGES = {
      building_max_distance_m: DISTANCE, pin_clearance_m: DISTANCE, building_clearance_m: DISTANCE,
      grow_m: DISTANCE, road_offset_m: DISTANCE, neighbour_gap_m: DISTANCE, house_street_m: DISTANCE,
      parking_reach_m: DISTANCE, lot_share_reach_m: DISTANCE, parking_max_extent_m: DISTANCE,
      building_margin_m: DISTANCE,
      approach_m: DISTANCE, pickup_m: DISTANCE, aisle_m: DISTANCE, snap_m: DISTANCE, unit_m: DISTANCE,
      large_building_m2: AREA, large_building_note_m2: AREA, neighbour_min_area_m2: AREA,
      neighbour_strip_min_area_m2: AREA, house_max_m2: AREA, small_building_m2: AREA, centre_max_m2: AREA,
      shared_lot_buildings: [1, 1_000, true], max_vertices: [4, 50, true], max_store_vertices: [3, 200, true],
      precision: [5, 15, true]
    }.freeze
    # Options where nil means "work it out" (by road class; halfway).
    NIL_ALLOWED = %i[road_offset_m neighbour_gap_m approach_m pickup_m snap_m unit_m aisle_m].freeze

    module_function

    # The recommended path: grow_trim, falling back to building when its
    # result fails validation. Returns the first valid result, else the last
    # attempt (not ok?, with every attempt's explanation).
    def propose(pin, features, **)
      features = Features.new(pin, features) unless features.is_a?(Features)
      failures = []
      CHAIN.each do |method|
        result = generate(method, pin, features, **)
        if result.ok?
          unless failures.empty?
            result.flags.unshift(:fallback)
            prepend_failures(result, failures)
          end
          return result
        end
        failures << ["#{method} failed (#{failure_reason(result)})", method]
        return prepend_failures(result, failures) if method == CHAIN.last
      end
    end

    # One method, no fallback. features: a Curtilage::Features or the raw list.
    def generate(method, pin, features, **options)
      raise ArgumentError, "unknown method #{method.inspect}" unless METHODS.include?(method)

      pin = Validation.pin(pin)
      opts = checked_options(options)
      features = Features.new(pin, features) unless features.is_a?(Features)
      features = choose_buildings(features, opts[:buildings], opts)
      log = Log.new([], [])
      log.note("dropped #{features.dropped} unusable OSM features", step: "drop_features") if features.dropped.positive?
      quality = pin_quality(features, opts)
      features, quality[:moved_from] = snap_pin(features, opts, log) if opts[:snap_m]
      xy, target = send(method, features, opts, log)
      finish(method, quality[:moved_from] ? features.pin : pin, [xy, target, features], log, opts)
        .tap { |r| r.pin_quality = quality.compact }
    end

    # DEFAULTS with the options applied. A misspelt option would otherwise be
    # silently ignored.
    def checked_options(options)
      unknown = options.keys - DEFAULTS.keys
      raise ArgumentError, "unknown option(s): #{unknown.join(", ")} (see Generator::DEFAULTS)" if unknown.any?

      opts = DEFAULTS.merge(options)
      check_choices(opts)
      raise ArgumentError, "validation must be a Hash of limits" unless opts[:validation].is_a?(Hash)

      Validation.limits(opts[:validation])
      RANGES.each { |key, range| check_range(key, opts[key], *range) }
      opts
    end

    def check_choices(opts)
      choices.each do |key, allowed|
        raise ArgumentError, "unknown #{key}: #{opts[key].inspect} (have: #{allowed.join(", ")})" \
          unless allowed.include?(opts[key])
      end
    end

    # The options that take one of a few names, and the names.
    def choices
      { scope: SCOPES, buildings: BUILDING_SOURCES, entrances: ENTRANCES, store_zone: [true, false],
        parcel_mode: PARCEL_MODES, shared_checks: [true, false], sidewalks: SIDEWALKS }
    end

    def check_range(key, value, min, max, whole)
      return if value.nil? && NIL_ALLOWED.include?(key)

      ok = value.is_a?(Numeric) && value.real? && value.to_f.finite? && value.between?(min, max) &&
           (!whole || value.is_a?(Integer))
      return if ok

      raise ArgumentError, "#{key} must be #{"a whole number " if whole}from #{min} to #{max}: #{value.inspect}"
    end

    # The building flavour: OSM only (default), OSM filled in with ML
    # footprints that don't overlap any OSM building, or ML footprints only.
    #
    # :osm_or_ml uses OSM alone unless no OSM building is under the pin or
    # within building_max_distance_m of it; then it fills in like
    # :osm_filled, so a site missing from OSM can still get premises (flagged
    # ml_footprint) while every other site is exactly as with :osm.
    def choose_buildings(features, source, opts = DEFAULTS)
      case source
      when :osm then features
      when :ml then features.with_buildings(features.ml_buildings)
      when :osm_or_ml then osm_in_reach?(features, opts) ? features : choose_buildings(features, :osm_filled)
      else
        extra = features.ml_buildings.reject do |m|
          features.buildings.any? { |b| b.near?(m) && Geometry.overlap?(b.hull, m.hull) }
        end
        features.with_buildings(features.buildings + extra)
      end
    end

    def osm_in_reach?(features, opts)
      features.buildings.any? { |b| Geometry.contains?(b.xy, [0.0, 0.0]) } ||
        !nearest_in_reach(features, opts, opts[:building_max_distance_m]).nil?
    end

    def finish(method, pin, shape, log, opts)
      xy, target, features = shape
      log.steps ||= []
      result = Result.new(method_name: method, pin: pin, explanation: log.notes, flags: log.flags, steps: log.steps,
                          building: target&.id, features: features,
                          provenance: { gem_version: VERSION, features_sha256: features.sha256, options: opts })
      unless xy
        result.validation = Validation.check(pin, nil)
        return result
      end

      premises = premises_xy(xy, target, opts, log)
      result.ring = ring_of(premises, pin, opts[:precision])
      add_store(result, premises, [target, features], opts, log) if target && opts[:store_zone]
      result.validation = Validation.check(pin, result.ring, **opts[:validation])
      result.details = details(target, premises, features, pin, log, precision: opts[:precision])
      add_zones(result, [premises, target, features], opts, log)
      flag_crosses_road(premises, features, log)
      check_shared(result, [premises, target, features], opts, log) if opts[:shared_checks]
      result
    end

    # The premises always hold the whole building (the store zone has to
    # sit inside them): widened to take it in if needed, and simplified only
    # in ways that keep it and the pin.
    def premises_xy(xy, target, opts, log)
      xy = Geometry.clean(Geometry.counter_clockwise(xy))
      return outline_xy(xy, target, opts, log) unless Geometry.convex?(xy)

      if target && !target.hull.all? { |p| inside?(xy, p) }
        wider = Geometry.counter_clockwise(Geometry.convex_hull(xy + target.hull))
        log.note("widened the premises to take in the whole building", step: "widen", features: [target.id],
                                                                       area_before_m2: m2(xy), area_after_m2: m2(wider))
        xy = wider
      end
      return xy if xy.size <= opts[:max_vertices]

      simple = Geometry.simplify_containing(xy, opts[:max_vertices], (target ? target.hull : []) + [[0.0, 0.0]])
      log.note("simplified #{xy.size} vertices to at most #{opts[:max_vertices]}",
               step: "simplify", rule: "max_vertices", area_before_m2: m2(xy), area_after_m2: m2(simple))
      simple
    end

    # Non-convex premises (entrances: :all) were built round the building
    # and pin; they're simplified only in ways that keep both inside (with
    # room for the store zone) and the outline simple, to max_vertices plus
    # four per entrance taken in (at most Validation's 50). If that can't be
    # done, the convex outline is used instead.
    def outline_xy(xy, target, opts, log)
      budget = outline_budget(opts, log)
      inner = [pin_square(opts).map { |p| p.map { |v| v.clamp(-0.5, 0.5) } }, *target&.hull&.then { |h| [h] }]
      margin = store_margin(opts[:precision]) + 0.01
      simple = Geometry.simplify_around(xy, budget, inner, margin)
      return simple if simple.size <= budget && !Geometry.self_intersects?(simple) &&
                       inner.all? { |r| Geometry.ring_inside?(r, simple, margin) }

      log.note("kept the convex outline: the detailed one couldn't be simplified to #{budget} corners",
               step: "simplify", rule: "max_vertices")
      premises_xy(Geometry.convex_hull(xy), target, opts, log)
    end

    def inside?(xy, point)
      Geometry.contains?(xy, point) || Geometry.distance_to_edges(xy, point) < 0.01
    end

    def failure_reason(result)
      return result.explanation.last if result.ring.nil?

      result.validation.errors.join(", ")
    end

    # Grow from the building toward its lot; trim at public roads and
    # railways (the premises never cross one) and short of neighbouring
    # buildings; then take in the site's parking, garages, canopies and
    # driveways (generator_lot.rb).
    def grow_trim(features, opts, log)
      target = find_building(features, opts, log)
      return [nil, nil] unless target

      poly = grown(target, opts[:grow_m], opts)
      log.note("grew the building rectangle by #{opts[:grow_m]} m", step: "grow", rule: "grow_m", features: [target.id],
                                                                    distance_m: opts[:grow_m], area_after_m2: m2(poly))
      poly = trim_at_roads(poly, features, target, opts, log)
      lots, shared = own_parking(features, target, opts, log)
      whole = whole_centre(shared, Site.new(features, target, opts, log)) if opts[:scope] == :centre
      return [whole, target] if whole

      claimed = lots.select { |lot| lot.kind == "building" }
      features = features.with_buildings(features.buildings - claimed) unless claimed.empty?
      poly = trim_at_neighbours(poly, features, target, opts, log)
      poly = take_lot(poly, lots, Site.new(features, target, opts, log, shared))
      [stop_at_edges(poly, Site.new(features, target, opts, log, nil), lots), target]
    end

    # Other businesses' lots, then (sidewalks: :out) the sidewalk.
    def stop_at_edges(poly, site, lots)
      features, target, opts, log = site.to_a
      poly = keep_off_other_lots(poly, features, target, lots + parcel_lots(features, target, opts), log)
      opts[:sidewalks] == :out ? trim_at_sidewalks(poly, features, target, opts, log) : poly
    end

    def take_lot(poly, lots, site)
      poly = add_parking(poly, lots, site) unless lots.empty?
      poly = add_all_entrances(poly, site) if site.opts[:entrances] == :all
      return poly if site.features.parcels.empty?

      grown = grow_in_parcels(poly, lots, site) if site.opts[:parcel_mode] == :grow
      grown || clip_to_parcel(poly, lots, site)
    end

    def neighbours(features, target, opts)
      features.buildings.reject { |b| b.equal?(target) || b.area < opts[:neighbour_min_area_m2] }
    end

    # Nearest first (ties by id): each cut depends on the ones before it, so
    # the closest building, which bounds the lot most, goes first, whatever
    # order the map data came in.
    def nearest_first(buildings, target)
      buildings.sort_by { |b| [Geometry.closest_points(target.hull, b.hull)[0], b.id.to_s] }
    end

    # The building's minimum rectangle plus a margin, trimmed at public
    # roads (premises never cross one).
    def building(features, opts, log)
      target = find_building(features, opts, log)
      return [nil, nil] unless target

      poly = grown(target, opts[:building_margin_m], opts)
      log.note("building rectangle grown by #{opts[:building_margin_m]} m",
               step: "grow", rule: "building_margin_m", features: [target.id], distance_m: opts[:building_margin_m],
               area_after_m2: m2(poly))
      [trim_at_roads(poly, features, target, opts, log), target]
    end

    # The building's rectangle grown by margin metres, taking in the pin.
    def grown(target, margin, opts)
      rect = target.rectangle
      box = Geometry.oriented_box(rect[:corners], rect[:angle], margin)
      Geometry.counter_clockwise(Geometry.convex_hull(box + pin_square(opts)))
    end

    # The smallest building under the pin, else the nearest one close enough.
    # Flags a large one: the site may be one unit of it.
    def find_building(features, opts, log)
      target = site_building(features, opts, log)
      if target&.kind == "ml_building"
        log.flag(:ml_footprint, "building #{target.id} is a machine-learned footprint, not mapped in OSM: " \
                                "check it exists", step: "check_building", features: [target.id])
      end
      if target && target.area < opts[:small_building_m2]
        log.flag(:small_building, "building is only #{target.area.round} m2: check it's the site " \
                                  "(a kiosk or drive-through), not a shed or canopy next to it",
                 step: "check_building", rule: "small_building_m2", features: [target.id])
      end
      if target && target.area > opts[:large_building_m2]
        log.flag(:large_building, "building is over #{opts[:large_building_m2]} m2: if it's shared " \
                                  "(strip mall, several tenants), check which part is the site",
                 step: "check_building", rule: "large_building_m2", features: [target.id])
      elsif target && target.area > opts[:large_building_note_m2]
        log.note("building is #{target.area.round} m2: large enough that it may be shared",
                 step: "check_building", rule: "large_building_note_m2", features: [target.id])
      end
      target
    end

    def site_building(features, opts, log)
      target = building_under_pin(features, log) || nearest_building(features, opts, log)
      target && LOT_TYPES.include?(target.category) ? shop_by_canopy(target, features, opts, log) : target
    end

    # A pin on a canopy (fuel pumps, a drive-through roof, mapped as
    # building=roof) means the business in the building beside it: that is
    # the store, and the canopy counts as part of its lot. Kept when no
    # building stands within CANOPY_SHOP_M.
    def shop_by_canopy(canopy, features, opts, log)
      gap = ->(b) { Geometry.closest_points(b.xy, canopy.xy).first }
      shops = features.buildings.select do |b|
        !LOT_TYPES.include?(b.category) && b.area >= opts[:neighbour_min_area_m2] && !home?(b, features, opts) &&
          gap.call(b) <= CANOPY_SHOP_M
      end
      shop = shops.min_by(&gap) or return canopy

      log.note("building #{canopy.id} is a #{canopy.category} (a canopy): the store is building #{shop.id} " \
               "beside it (#{shop.area.round} m2), the canopy part of its lot",
               step: "find_building", features: [canopy.id, shop.id])
      shop
    end

    def building_under_pin(features, log)
      target = features.buildings.select { |b| Geometry.contains?(b.xy, [0.0, 0.0]) }.min_by(&:area)
      if target
        log.note("building #{target.id} is under the pin (#{target.area.round} m2)", step: "find_building",
                                                                                     features: [target.id])
      end
      target
    end

    # Why no building was found, as a hint: usually it's missing from OSM,
    # which machine-learned footprints often fill.
    def missing_hint(opts)
      return "" unless opts[:buildings] == :osm

      " (it may be missing from OpenStreetMap: try buildings: :osm_or_ml)"
    end

    # A tiny structure (a canopy or kiosk roof) right by the pin loses to a
    # real building in reach: the canopy then counts as part of the lot.
    def nearest_building(features, opts, log)
      distance, target = nearest_in_reach(features, opts, opts[:building_max_distance_m])
      if target
        log.flag(:building_not_under_pin, "no building under the pin; using building #{target.id}, " \
                                          "#{distance.round} m away (#{target.area.round} m2)",
                 step: "find_building", rule: "building_max_distance_m", features: [target.id],
                 distance_m: distance.round(1))
        target
      else
        log.note("no building within #{opts[:building_max_distance_m]} m of the pin#{missing_hint(opts)}",
                 step: "find_building", rule: "building_max_distance_m", distance_m: opts[:building_max_distance_m])
        nil
      end
    end

    # Cuts along each public road's stretch beside the site, following its
    # overall direction: premises line up with the kerb, which may be at an
    # angle to the building. A stretch within ROAD_SNAP_DEG of a building side
    # is snapped square to it, so short bends at junctions average out.
    #
    # Stretches are applied nearest first: once the nearest road has trimmed
    # the polygon, a road beyond it (say the far side of a junction) no
    # longer reaches it, so its extended line can't slice across the lot.
    def trim_at_roads(poly, features, target, opts, log)
      road_stretches(features, target, opts).each do |road, run, offset|
        next unless run.any? { |p| Geometry.contains?(poly, p) || Geometry.distance_to_edges(poly, p) < offset }

        line = fit_direction(run, target)
        trimmed, used = trim_along(poly, line, target, offset, [opts[:building_clearance_m], opts[:pin_clearance_m]])
        next note_kept_road(log, road, line, target, trimmed) if trimmed.nil? || trimmed.equal?(poly)
        next if trimmed.size < 3

        note_trim(log, road, [used, offset], [poly, trimmed], opts)
        poly = trimmed
      end
      poly
    end

    # Clips at the line, moved toward the pin by up to offset metres but
    # never closer than clearance metres to the building (the pavement in
    # front of a building on the street stays in the premises) or to the pin
    # (a pin dropped on the pavement stays inside). clearance: [building m,
    # pin m]. Returns
    # [polygon, offset used], [poly, 0] when the pin is on the line, or nil
    # when the centreline itself would cut the building.
    def trim_along(poly, line, target, offset, clearance = [0, 0])
      origin, direction = line
      normal = [direction[1], -direction[0]]
      pin_side = side([0.0, 0.0], origin, normal)
      return [poly, 0] if pin_side.abs < 1e-6

      normal = normal.map(&:-@) if pin_side.positive?
      building_side = target.hull.map { |p| side(p, origin, normal) }.max
      return nil if building_side > 0.5

      offset = offset.clamp(0, room(building_side, pin_side, clearance))
      origin = [origin[0] - (normal[0] * offset), origin[1] - (normal[1] * offset)]
      [Geometry.clip_half_plane(poly, origin, normal), offset]
    end

    # How far toward the pin a road trim may move: short of the building and
    # of the pin by their clearances, never past the centreline.
    def room(building_side, pin_side, clearance)
      room = [-building_side - clearance[0], pin_side.abs - clearance[1]].min
      room.negative? ? 0 : room
    end

    # Half the road's width when the caller gives no fixed offset.
    def road_offset(road, opts)
      opts[:road_offset_m] || ROAD_HALF_WIDTH_M.fetch(road.highway, ROAD_HALF_WIDTH_M["link"])
    end

    def trim_at_neighbours(poly, features, target, opts, log)
      hull = target.hull
      area = Geometry.bounds(poly)
      near = neighbours(features, target, opts).select { |other| Geometry.bounds_near?(area, other.bounds) }
      nearest_first(near, target).each do |other|
        other_hull = other.hull
        next unless Geometry.overlap?(other_hull, poly)

        if Geometry.overlap?(other_hull, hull)
          log.note("building #{other.id} touches the building, so it can't be split off",
                   step: "keep_neighbour", features: [other.id])
          next
        end
        home = home?(other, features, opts) && (behind_home?(other, target, features) ? :behind : :beside)
        strip = neighbour_strip(other, home, opts)
        trimmed = split_from_neighbour(poly, hull, other_hull, target.rectangle[:angle], stop: strip_stop(strip))
        next if trimmed.size < 3

        explain_cut(log, other, home, strip, area_before_m2: m2(poly), area_after_m2: m2(trimmed))
        poly = trimmed
      end
      poly
    end

    HALFWAY = ->(near, far) { (near + far) / 2 }

    # The strip left to a neighbour, or nil to split halfway. Pavement
    # between two buildings usually belongs to one of them, and the site's
    # own lot is the likelier owner, so claim it up to a narrow strip.
    # Small neighbours (houses, below neighbour_strip_min_area_m2) keep the
    # halfway split: their yard isn't the site's.
    def neighbour_strip(other, home, opts)
      gap = opts[:neighbour_gap_m]
      return nil if home == :behind

      gap if gap && other.area >= opts[:neighbour_strip_min_area_m2]
    end

    # A home: typed as one, or (untyped, as mappers often leave it) a small
    # building with other small buildings close by, like a residential street.
    def home?(other, features, opts)
      return true if HOUSE_TYPES.include?(other.category)
      return false if other.category || other.area >= opts[:house_max_m2]

      small = features.buildings.count do |b|
        !b.equal?(other) && b.category.nil? && b.area < opts[:house_max_m2] && b.near?(other, opts[:house_street_m])
      end
      small >= 2
    end

    # Whether the site is behind the home: across its back yard, judged by
    # which way the home faces its nearest street. Beside or in front of a
    # home, the lot runs up to the usual strip; behind it, only halfway.
    def behind_home?(home, target, features)
      centre = Geometry.centroid(home.hull)
      street = nearest_street_point(centre, features)
      return true unless street

      front = [street[0] - centre[0], street[1] - centre[1]]
      site = Geometry.centroid(target.hull).zip(centre).map { |a, b| a - b }
      cosine = Geometry.dot(front, site) / ((Math.hypot(*front) * Math.hypot(*site)) + 1e-9)
      cosine < -0.5
    end

    def nearest_street_point(point, features) = nearest_street(point, features)&.last

    # [public road, its point nearest point], or nil without public roads.
    def nearest_street(point, features)
      pairs = features.public_roads.flat_map do |road|
        road.xy.each_cons(2).map { |a, b| [road, Geometry.closest_point_on_segment(point, a, b)] }
      end
      pairs.min_by { |_, p| Geometry.distance(p, point) }
    end

    # Never less than halfway: a narrow gap is still split down the middle.
    def strip_stop(strip)
      return HALFWAY unless strip

      ->(near, far) { [(near + far) / 2, far - strip].max }
    end

    # Cuts between the building and a neighbour (halfway by default), square
    # to one of the building's sides (hand-drawn premises are rectangles): of
    # the sides facing the neighbour with a clear gap, the cut that keeps the
    # most lot. Falls back to a cut across the line between their nearest
    # points.
    def split_from_neighbour(poly, hull, other, angle, stop: HALFWAY)
      origin, normal = neighbour_line(poly, hull, other, angle, stop)
      normal ? Geometry.clip_half_plane(poly, origin, normal) : poly
    end

    # The cut split_from_neighbour makes, as [origin, outward normal] (the
    # neighbour's side is where (p - origin) . normal > 0), or nil when the
    # buildings' nearest points coincide.
    def neighbour_line(poly, hull, other, angle, stop = HALFWAY)
      lines = 4.times.filter_map { |k| square_line(hull, other, angle + (k * Math::PI / 2), stop) }
      return diagonal_line(hull, other, stop) if lines.empty?

      lines.max_by do |origin, normal|
        cut = Geometry.clip_half_plane(poly, origin, normal)
        cut.size >= 3 ? Geometry.area(cut) : 0
      end
    end

    def diagonal_line(hull, other, stop)
      _, p, q = Geometry.closest_points(hull, other)
      normal = [q[0] - p[0], q[1] - p[1]]
      length = Math.hypot(*normal)
      return nil if length < 1e-6

      normal = normal.map { |v| v / length }
      at = stop.call(Geometry.dot(p, normal), Geometry.dot(q, normal))
      [[normal[0] * at, normal[1] * at], normal]
    end

    # The cut facing direction (radians) where stop puts it in the gap, or
    # nil when the buildings overlap along that direction.
    def square_line(hull, other, direction, stop)
      normal = [Math.cos(direction), Math.sin(direction)]
      near = hull.map { |p| Geometry.dot(p, normal) }.max
      far = other.map { |p| Geometry.dot(p, normal) }.min
      return nil unless far > near

      at = stop.call(near, far)
      [[normal[0] * at, normal[1] * at], normal]
    end

    def side(point, origin, normal)
      ((point[0] - origin[0]) * normal[0]) + ((point[1] - origin[1]) * normal[1])
    end

    def pin_square(opts)
      c = opts[:pin_clearance_m]
      [[-c, -c], [c, -c], [c, c], [-c, c]]
    end

    def road_label(road)
      kind = PUBLIC_HIGHWAYS.include?(road.highway) ? "road" : "railway"
      name = road.name.to_s.empty? ? "#{kind} #{road.id}" : road.name
      "#{name} (#{road.highway})"
    end
  end
end
