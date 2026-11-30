# frozen_string_literal: true

require_relative "test_helper"

# sidewalks: :out, on made-up places.
class SidewalksTest < Minitest::Test
  include SyntheticScene

  def footway(id, points, kind: "footway") = road(id, nil, points).merge("feature" => kind)

  # The usual scene (a secondary road 40 m south) with a footway along the
  # road 10 m from its centreline, and one crossing the road.
  def raw
    scene + [footway(7, [[-200, -30], [200, -30]]), footway(8, [[15, -60], [15, -20]])]
  end

  def min_y(result) = xy(result).map(&:last).min

  def test_premises_stop_at_the_sidewalk
    kept = Curtilage.generate(PIN, raw, method: :grow_trim, sidewalks: :keep)
    out = Curtilage.generate(PIN, raw, method: :grow_trim)

    assert_operator min_y(kept), :<, -31 # the kerb (7 m half width): 33 m south
    assert_in_delta(-29, min_y(out), 0.2) # 1 m short of the sidewalk's line
    assert(out.steps.any? { |s| s[:step] == "trim_sidewalk" })
    assert out.ok?
  end

  # A sidewalk 1.5 m from the wall: the trim stays 1 m off the wall
  # rather than going the full 1 m past the sidewalk's line.
  def test_the_trim_stays_off_the_wall
    near = scene + [road(5, "residential", [[-200, -17], [200, -17]]), footway(6, [[-200, -9], [200, -9]])]

    assert_in_delta(-8.5, min_y(Curtilage.generate(PIN, near, method: :grow_trim)), 0.05)
  end

  # A cut 5 m deep takes the strip by the kerb; one 15 m deep would take
  # the lot, so it's skipped, with a step saying so.
  def test_a_cut_deep_into_the_lot_is_skipped
    square = [[-20, -20], [20, -20], [20, 20], [-20, 20]]
    cut = ->(y) { Curtilage::Geometry.clip_half_plane(square, [0, y], [0, -1]) }
    notes = []
    log = Object.new
    log.define_singleton_method(:note) { |text, **step| notes << step.merge(text: text) }
    walk = Curtilage::Features::Line.new(id: 7, highway: "footway", name: nil, xy: [])

    refute Curtilage::Generator.too_deep?(square, cut.call(-15), walk, log)
    assert Curtilage::Generator.too_deep?(square, cut.call(-5), walk, log)
    assert_equal(["keep_sidewalk"], notes.map { |n| n[:step] })
  end

  # One long path (as Overture joins them): 120 m along the road, then
  # 100 m away from it. Judged whole it's beside the road for only 55% of
  # its length; judged in pieces, the stretch along the road is a sidewalk.
  def test_a_long_path_turning_off_the_street_still_counts
    turning = scene + [footway(9, [[-60, -30], [60, -30], [60, -130]])]

    assert_equal [9], Curtilage::Generator.sidewalks(Curtilage::Features.new(PIN, turning)).map(&:id).uniq
    assert_in_delta(-29, min_y(Curtilage.generate(PIN, turning, method: :grow_trim)), 0.2)
  end

  def test_only_paths_along_a_road_are_sidewalks
    features = Curtilage::Features.new(PIN, raw)

    assert_equal [7], Curtilage::Generator.sidewalks(features).map(&:id).uniq
    assert_equal %w[footway footway], features.footways.map(&:highway)
  end

  # Out is the default; the arrival preset keeps the sidewalk.
  def test_arrival_keeps_the_sidewalk_and_unknown_values_are_refused
    assert_equal Curtilage.generate(PIN, scene).ring, Curtilage.generate(PIN, raw, preset: :arrival).ring
    refute_equal Curtilage.generate(PIN, scene).ring, Curtilage.generate(PIN, raw).ring
    assert_raises(ArgumentError) { Curtilage.generate(PIN, raw, sidewalks: :maybe) }
  end

  # A service road Overture marks as an alley, 20 m north of the building,
  # bounds the premises like a public road (2.5 m short) with alleys: :out;
  # by default it's a service road.
  def test_alleys_bound_the_premises
    alley = road(9, "service", [[-200, 20], [200, 20]]).merge("feature" => "alley")
    kept = Curtilage.generate(PIN, scene + [alley], method: :grow_trim)
    out = Curtilage.generate(PIN, scene + [alley], method: :grow_trim, alleys: :out)

    assert_operator xy(kept).map(&:last).max, :>, 30
    assert_in_delta 17.5, xy(out).map(&:last).max, 0.2
    assert_equal [9], Curtilage::Features.new(PIN, scene + [alley]).alleys.map(&:id)
  end
end
