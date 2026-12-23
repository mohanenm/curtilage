# frozen_string_literal: true

require_relative "test_helper"
require "open3"
require "tmpdir"

class ConfigTest < Minitest::Test
  def teardown
    Curtilage.reset_config!
  end

  def test_environment_defaults_and_configure
    assert_equal :auto, Curtilage.config.source
    Curtilage.configure do |c|
      c.duckdb = "/opt/duckdb"
      c.source = :overture
    end

    assert_equal "/opt/duckdb", Curtilage.duckdb_options[:duckdb]
    assert_equal "/x/duckdb", Curtilage.duckdb_options(duckdb: "/x/duckdb")[:duckdb]
    assert_equal :overture, Curtilage.config.source
  end

  def test_an_unknown_offline_value_raises
    with_env("CURTILAGE_OFFLINE" => "on") { assert_raises(ArgumentError) { Curtilage.switch("CURTILAGE_OFFLINE") } }
    with_env("CURTILAGE_OFFLINE" => "YES") { assert Curtilage.switch("CURTILAGE_OFFLINE") }
    Curtilage.configure { |c| c.offline = 1 }

    assert_raises(ArgumentError) { Curtilage.offline? }
  end

  # Builds are kept in the user's cache folder unless told otherwise; an
  # empty CURTILAGE_CACHE_DIR, or nowhere writable, means temporary folders.
  def test_default_cache_folder
    Dir.mktmpdir do |home|
      with_env("CURTILAGE_CACHE_DIR" => nil, "XDG_CACHE_HOME" => nil, "HOME" => home) do
        assert_equal File.join(home, ".cache", "curtilage"), Curtilage.config.cache_dir
        Curtilage.reset_config!
        ENV["XDG_CACHE_HOME"] = File.join(home, "xdg")

        assert_equal File.join(home, "xdg", "curtilage"), Curtilage.config.cache_dir
        Curtilage.reset_config!
        File.chmod(0o500, home)

        assert_nil Curtilage.config.cache_dir unless Process.uid.zero? # root can write anyway
        File.chmod(0o700, home)
        Curtilage.reset_config!
        ENV["CURTILAGE_CACHE_DIR"] = ""

        assert_nil Curtilage.config.cache_dir
      end
    end
  end

  def with_env(values)
    saved = values.keys.to_h { [_1, ENV.fetch(_1, nil)] }
    values.each { |k, v| ENV[k] = v }
    Curtilage.reset_config!
    yield
  ensure
    saved.each { |k, v| ENV[k] = v }
  end

  # premises picks its data source from the configuration; with no data at
  # all for a pin, the result says so instead of raising.
  def test_premises_without_data_is_flagged
    result = Curtilage.premises([-80.0, 35.0], catalogue: Curtilage::Catalogue.new([]))

    refute_predicate result, :ok?
    assert_includes result.flags, :no_data
  end

  # A fake DuckDB that exits silently on its first call and answers on the
  # second: the stalled-read case.
  def test_overture_retries_a_silent_failure_once
    Dir.mktmpdir do |dir|
      fake = File.join(dir, "duckdb")
      File.write(fake, <<~SH)
        #!/bin/sh
        calls="$(dirname "$0")/calls"
        n=$(( $(cat "$calls" 2>/dev/null || echo 0) + 1 ))
        echo "$n" > "$calls"
        cat > /dev/null
        [ "$n" -eq 1 ] && exit 1
        echo "[]"
      SH
      File.chmod(0o755, fake)

      assert_equal [], Curtilage::Overture.run("SELECT 1;", { duckdb: fake })
      assert_equal "2", File.read(File.join(dir, "calls")).strip
    end
  end

  def test_cli_help_and_usage
    exe = File.expand_path("../exe/curtilage", __dir__)
    lib = File.expand_path("../lib", __dir__)
    out, = Open3.capture2("ruby", "-I", lib, exe, "--help")

    assert_includes out, "curtilage generate (--pin LNG,LAT ... | --in FILE)"
    assert_includes out, "curtilage preview"
    _, err, status = Open3.capture3("ruby", "-I", lib, exe, "generate")

    refute_predicate status, :success?
    assert_includes err, "give --pin LNG,LAT or --in FILE"
  end
end
