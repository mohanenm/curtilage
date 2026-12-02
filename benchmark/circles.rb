# frozen_string_literal: true

# The baselines (rake benchmark:circles): a circle of each radius round the
# pin, and the building alone (its rectangle grown 20 m, trimmed at public
# roads: method: :building, the simplest thing the rules should beat),
# scored on the labels like a result, per role and held-out set, totals
# only. Held-out sites come in only with the release check.
module CurtilageBenchmark
  CIRCLE_RADII = [50, 75].freeze

  module_function

  def circle_ring(pin, radius)
    angles = (0...64).map { |k| k * Math::PI / 32 }
    ring = G.unproject(angles.map { |a| [radius * Math.cos(a), radius * Math.sin(a)] }, pin)
    ring + [ring.first]
  end

  # The run's options (buildings: and any site's own), with method: :building.
  def building_ring(site, features, options)
    opts = symbolised(options.merge(site.fetch("options", {}))).merge(method: :building)
    Curtilage.generate(site["pin"], features, **opts).ring
  end

  # { name => ->(site) { ring } }: circles, then the building when its map data is given.
  def baselines(data, options)
    circles = CIRCLE_RADII.to_h { |r| ["circle #{r} m", ->(s) { circle_ring(s["pin"], r) }] }
    data ? circles.merge("building +20 m" => ->(s) { building_ring(s, data.fetch(s["id"]), options) }) : circles
  end

  def baseline_line(name, pairs, (baseline, ring), (view_name, view))
    st = rates(pairs.map { |s, l| score_labels(view, ring.call(s), l, s["pin"]) })
    "#{name.ljust(16)} #{pairs.size.to_s.rjust(2)} sites  #{baseline.ljust(14)} #{view_name.ljust(7)} " \
      "#{st["in_caught"]} / #{st["out_included"]}"
  end

  # Lines: per group, baseline and view, in caught / out taken in.
  def circle_report(sites, views, data = nil, options = {})
    labels_by_id = sites.to_h { |s| [s["id"], labels(s["id"], paths[:labels])] }.compact
    role_groups(sites.select { |s| labels_by_id[s["id"]] }).flat_map do |name, group|
      pairs = group.map { |s| [s, labels_by_id[s["id"]]] }
      baselines(data, options).to_a.product(views.to_a).map { |b, v| baseline_line(name, pairs, b, v) }
    end
  end
end
