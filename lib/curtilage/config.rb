# frozen_string_literal: true

# Settings shared by every call, so callers don't pass them each time.
# Defaults come from the environment:
#
#   CURTILAGE_DUCKDB      path to the DuckDB CLI (default: "duckdb" on PATH)
#   CURTILAGE_EXTENSIONS  DuckDB extension folder (default: DuckDB's own)
#   CURTILAGE_CACHE_DIR   where on-demand builds are kept (default:
#                         $XDG_CACHE_HOME/curtilage or ~/.cache/curtilage;
#                         empty for temporary folders deleted after each run)
#   CURTILAGE_SOURCE      auto (default), geofabrik or overture
#   CURTILAGE_DUCKDB_TIMEOUT  seconds a lookup or Overture query may take
#                         before DuckDB is stopped (default 600)
#   CURTILAGE_OFFLINE     1: never touch the network (no downloads, no
#                         extension installs, no Overture or bucket reads)
#
#   Curtilage.configure do |c|
#     c.cache_dir = "/var/cache/curtilage"
#     c.source = :overture
#   end
module Curtilage
  Config = Struct.new(:duckdb, :extension_directory, :cache_dir, :source, :duckdb_timeout, :offline,
                      keyword_init: true)

  def self.config
    @config ||= Config.new(
      duckdb: ENV.fetch("CURTILAGE_DUCKDB", "duckdb"),
      extension_directory: ENV.fetch("CURTILAGE_EXTENSIONS", nil),
      cache_dir: ENV.fetch("CURTILAGE_CACHE_DIR") { default_cache_dir }.then { _1.to_s.empty? ? nil : _1 },
      source: ENV.fetch("CURTILAGE_SOURCE", "auto").to_sym,
      duckdb_timeout: seconds(ENV.fetch("CURTILAGE_DUCKDB_TIMEOUT", "600")),
      offline: switch("CURTILAGE_OFFLINE")
    )
  end

  # Anything else raises rather than quietly staying online.
  def self.offline?
    return config.offline == true if [true, false, nil].include?(config.offline)

    raise ArgumentError, "offline must be true or false: #{config.offline.inspect}"
  end

  def self.switch(name)
    value = ENV.fetch(name, "").strip.downcase
    return true if %w[1 true yes].include?(value)
    return false if %w[0 false no].include?(value) || value.empty?

    raise ArgumentError, "#{name} must be 1, true, yes, 0, false or no: #{value.inspect}"
  end

  # A state's build takes minutes and a few hundred MB: keep it for the next
  # run. Nil (temporary folders) where nothing can be written, such as a
  # read-only home in a container, or where there's no home at all.
  def self.default_cache_dir
    base = ENV.fetch("XDG_CACHE_HOME", "")
    dir = File.join(base.empty? ? File.join(Dir.home, ".cache") : base, "curtilage")
    existing = dir
    existing = File.dirname(existing) until File.exist?(existing)
    File.writable?(existing) ? dir : nil
  rescue ArgumentError # no home folder
    nil
  end

  # Raises if offline mode forbids what's about to happen.
  def self.online!(what)
    raise Error, "offline mode (CURTILAGE_OFFLINE) forbids #{what}" if offline?
  end

  def self.seconds(value)
    number = Float(value, exception: false)
    raise ArgumentError, "CURTILAGE_DUCKDB_TIMEOUT must be a number of seconds: #{value.inspect}" \
      unless number&.positive? && number.finite?

    number
  end

  def self.configure
    yield config
    config
  end

  # Back to the environment defaults (mostly for tests).
  def self.reset_config!
    @config = nil
  end

  # The DuckDB settings for Lookup, Build and Overture: explicit options win
  # over the configuration.
  def self.duckdb_options(options = {})
    defaults = { duckdb: config.duckdb, extension_directory: config.extension_directory }.compact
    defaults.merge(options.compact)
  end
end
