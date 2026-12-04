# frozen_string_literal: true

require_relative "test_helper"

# Overture reads (source: :overture, and :auto's scattered pins) use ML
# footprints only where OSM has no building near the pin, unless buildings:
# is given. Overture is stubbed: made-up features, no network.
class OvertureDefaultTest < Minitest::Test
  include SyntheticScene

  def only_ml
    [polygon("ml_building", -1, -10, -7.5, 10, 7.5), road(4, "secondary", [[-200, -40], [200, -40]])]
  end

  def read(features, **)
    with_stub(Curtilage::Overture, :features_many, ->(pins, **) { pins.map { features } }) do
      Curtilage.generate_many([PIN], source: :overture, data: { release: "2026-11-18.0" }, **).first
    end
  end

  def test_missing_building_is_filled_from_ml_footprints
    result = read(only_ml)

    assert_predicate result, :ok?
    assert_includes result.flags, :ml_footprint
    assert_equal :osm_or_ml, result.provenance.dig(:options, :buildings)
  end

  def test_an_explicit_choice_wins
    refute_predicate read(only_ml, buildings: :osm), :ok?
  end

  # lookup: options documented for Overture reads reach them.
  def test_lookup_options_reach_overture_reads
    seen = nil
    features = only_ml
    reader = lambda do |pins, **opts|
      seen = opts
      pins.map { features }
    end
    with_stub(Curtilage::Overture, :features_many, reader) do
      Curtilage.generate_many([PIN], source: :overture, data: { release: "2026-11-18.0" },
                                     lookup: { memory_limit: "3GB", timeout: 900, max_output: 1_000, radius_deg: 0.002,
                                               setup_sql: "SELECT 1;" })
    end

    assert_equal({ memory_limit: "3GB", timeout: 900, max_output: 1_000, radius_deg: 0.002, setup_sql: "SELECT 1;" },
                 seen.slice(:memory_limit, :timeout, :max_output, :radius_deg, :setup_sql))
  end

  # setup_sql runs after httpfs is loaded, so it can set DuckDB's http_proxy
  # for Overture reads (the reference says so).
  def test_setup_sql_comes_after_httpfs
    sql = Curtilage::Overture.send(:setup, { setup_sql: "SET http_proxy = 'proxy.example:3128';" }, remote: true)

    assert_operator sql.index("SET http_proxy"), :>, sql.index(Curtilage::DuckDB.load_sql("httpfs"))
  end

  def test_sites_with_an_osm_building_are_unchanged
    with_ml = scene + [polygon("ml_building", -2, -30, -6, -24, 6)]

    assert_equal Curtilage.generate(PIN, with_ml).ring, read(with_ml).ring
  end
end
