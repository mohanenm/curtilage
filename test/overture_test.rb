# frozen_string_literal: true

require_relative "test_helper"
require "json"

# Offline: checks the SQL Overture reads are built from, not the network.
class OvertureTest < Minitest::Test
  O = Curtilage::Overture
  BOX = [-80.004, 34.996, -79.996, 35.004].freeze
  FILES = ["s3://overturemaps-us-west-2/release/x/theme=buildings/type=building/part-1.parquet"].freeze

  def test_buildings_split_osm_from_other_sources
    assert_includes O.columns("building"),
                    "WHEN sources[1].dataset = 'OpenStreetMap' THEN 'building' ELSE 'ml_building'"
    # The source reaches the results (for attribution), and every
    # collection's scan has the column, so the UNION lines up.
    assert_includes O.grouped_scan("building", FILES, [0], [BOX]), "d.source"
    %w[building segment infrastructure].each { |c| assert_includes O.columns(c), "AS source" }
    assert_includes O.filter("building"), "NOT coalesce(is_underground, false)"
  end

  def test_segments_keep_ground_level_roads_and_rail
    assert_includes O.filter("segment"), "['is_tunnel', 'is_bridge']"
    assert_includes O.columns("segment"), "'standard_gauge' THEN 'rail'"
    assert_includes O.columns("segment"), "class || '_link'"
    # Footpaths, as their own kind: sidewalks where Overture marks them.
    assert_includes O.filter("segment"), "class = 'footway')"
    assert_includes O.columns("segment"), "WHEN subclass = 'sidewalk' THEN 'sidewalk' ELSE 'footway'"
  end

  # Pins sharing files share one scan; rows go back to each pin by box.
  def test_pins_in_the_same_files_share_a_scan
    other = [-80.014, 34.996, -80.006, 35.004]
    files = { [0, "building"] => FILES, [1, "building"] => FILES }
    sql = O.data_sql([BOX, other], files, {})

    assert_equal 1, sql.scan("read_parquet").size
    assert_includes sql, "p.pin_index IN (0, 1)"
    assert_includes sql, "INSERT INTO boxes VALUES (0, -80.004"
  end

  def test_no_files_no_scan
    assert_equal "SELECT 1 WHERE false;", O.data_sql([BOX], {}, {})
  end

  def test_rejects_bad_pins
    assert_raises(ArgumentError) { O.box([200, 0], 0.004) }
  end

  def test_unknown_source
    assert_raises(ArgumentError) { Curtilage.generate_many([[-80.0, 35.0]], source: :bing) }
  end

  # Non-OSM buildings are credited by their source, only when the result
  # could use them, and their names are cleaned like any map text.
  def test_attribution_names_the_building_sources_used
    scene = Object.new.extend(SyntheticScene)
    ml = scene.polygon("ml_building", 9, -10, -7.5, 10, 7.5).merge("source" => "Microsoft ML Buildings")
    odd = scene.polygon("ml_building", 10, 50, -10, 70, 10).merge("source" => "Odd\u0007 Source\n#{"x" * 200}")
    pin = SyntheticScene::PIN

    filled = Curtilage.generate(pin, [ml, odd], buildings: :osm_filled)
    credits = O.attribution(filled.features)

    assert_equal O::ATTRIBUTION, credits.first(2)
    assert_includes credits, "Building footprints: Microsoft ML Buildings (via Overture Maps)"
    assert(credits.none? { |c| c.match?(/[[:cntrl:]]/) })
    assert(credits.all? { |c| c.size <= 125 })
    assert_equal O::ATTRIBUTION, O.attribution(Curtilage.generate(pin, [ml], buildings: :osm).features)
    assert_equal O::ATTRIBUTION, O.attribution(nil)
  end

  def test_release_names_are_checked
    assert_equal "2026-11-18.0", O.release(release: "2026-11-18.0")
    ["../x", "2026-11-18.0/../../y", "latest", ""].each do |bad|
      assert_raises(ArgumentError) { O.release(release: bad) } unless bad.empty?
    end
  end

  # A dense batch over the output cap is read in halves, down to one box;
  # one box over the cap still fails.
  def test_a_batch_over_the_output_cap_is_split
    sizes = []
    run = lambda do |sql, _options, **|
      n = Integer(sql[/n=(\d+)/, 1])
      sizes << n
      raise Curtilage::OutputTooLarge, "over the cap" if n > 1

      [{ "pin_index" => 0, "feature" => "road", "geometry" => "{}" }]
    end
    with_stub(O, :file_index, ->(*) { "index" }) do
      with_stub(O, :files_for, ->(*) { {} }) do
        with_stub(O, :data_sql, ->(batch, *) { "n=#{batch.size}" }) do
          with_stub(O, :run, run) do
            lists = O.features_many([[-80.0, 35.0]] * 3)

            assert_equal [1, 1, 1], lists.map(&:size)
            assert_equal [3, 1, 2, 1, 1], sizes
          end
        end
      end
    end
  end

  def test_only_whole_links_into_overtures_bucket
    ok = "s3://overturemaps-us-west-2/release/2026-11-18.0/theme=buildings/type=building/part-00001-c000.zstd.parquet"

    assert Curtilage::Overture.send(:file_link?, ok)
    refute Curtilage::Overture.send(:file_link?, "#{ok}?s3_endpoint=evil.example&s3_use_ssl=false")
    refute Curtilage::Overture.send(:file_link?, "s3://overturemaps-us-west-2-evil/x.parquet")
  end
end
