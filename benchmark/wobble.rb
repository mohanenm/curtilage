# frozen_string_literal: true

# Pin wobble (rake benchmark:wobble): each scored site's pin moved 5, 10 and
# 20 m toward eight compass points, generated again from the same cached map
# data and scored on the labels, per role and held-out set, totals only.
# Geocoded pins are often this far off, and a moved pin can pick another
# building: "same building" is the share of runs that kept the original's.
module CurtilageBenchmark
  WOBBLE_M = [0, 5, 10, 20].freeze
  WOBBLE_DIRECTIONS = 8

  module_function

  def wobbled_pins(pin, metres)
    return [pin] if metres.zero?

    (0...WOBBLE_DIRECTIONS).map do |k|
      angle = k * 2 * Math::PI / WOBBLE_DIRECTIONS
      G.unproject([[metres * Math.cos(angle), metres * Math.sin(angle)]], pin).first
    end
  end

  # [label score, same building as the unmoved pin] for each moved pin.
  # ctx: { data:, labels:, options:, view: }, by site id where it varies.
  def wobble_runs(site, ctx, metres)
    opts = symbolised(ctx[:options].merge(site.fetch("options", {})))
    features = ctx[:data].fetch(site["id"])
    home = Curtilage.generate(site["pin"], features, **opts).building
    wobbled_pins(site["pin"], metres).map do |pin|
      result = Curtilage.generate(pin, features, **opts)
      [score_labels(ctx[:view], result.ring, ctx[:labels][site["id"]], site["pin"]), result.building == home]
    end
  end

  def wobble_line(name, group, ctx, metres)
    runs = group.flat_map { |s| wobble_runs(s, ctx, metres) }
    st = rates(runs.map(&:first))
    same = (100.0 * runs.count(&:last) / runs.size).round
    "#{name.ljust(16)} #{group.size.to_s.rjust(2)} sites  #{metres.to_s.rjust(2)} m  " \
      "#{st["in_caught"]} / #{st["out_included"]}  same building #{same}%"
  end

  # Lines: per group and distance, in caught / out taken in, and same building.
  def wobble_report(sites, view, data, options)
    labels_by_id = sites.to_h { |s| [s["id"], labels(s["id"], paths[:labels])] }.compact
    ctx = { data: data, labels: labels_by_id, options: options, view: view }
    role_groups(sites.select { |s| labels_by_id[s["id"]] }).flat_map do |name, group|
      WOBBLE_M.map { |metres| wobble_line(name, group, ctx, metres) }
    end
  end
end
