# frozen_string_literal: true

require "json"

module Curtilage
  # Writing a big run as it goes (the command line's generate): NDJSON and
  # CSV are streamed chunk by chunk, so memory stays flat, into OUT.part
  # (renamed to OUT at the end, so readers never see half a file), which
  # --resume picks up after a crash or Ctrl-C. GeoJSON and KML are single
  # documents, so they're written whole at the end. GeoParquet, GeoPackage
  # and FlatGeobuf stream NDJSON into OUT.part and are converted by DuckDB
  # at the end (GisFormats).
  class Batch
    CHUNK = 500
    STREAMED = %i[ndjson csv].freeze
    CONVERTED = GisFormats::FORMATS

    # done: ids already in the part file (and those added since);
    # resumed: how many sites the part file held, and how many were ok.
    attr_reader :done, :resumed

    # out: a path, or nil for io. resume: carry on from OUT.part. duckdb:
    # { duckdb:, extension_directory: } for the converted formats.
    def initialize(format:, out: nil, store: true, resume: false, output: $stdout, duckdb: {})
      @target = format.to_sym
      @format = CONVERTED.include?(@target) ? :ndjson : @target
      @out = out
      @store = CONVERTED.include?(@target) || store
      @io = output
      @duckdb = duckdb
      @done = Set.new
      @resumed = [0, 0]
      @buffer = [[], []]
      check(out, resume)
      if out && streamed?
        open_part(resume)
      elsif streamed? && @format == :csv
        @io.write(Formats.csv_text([Formats::CSV_COLUMNS]))
      end
    end

    def streamed? = STREAMED.include?(@format)

    def check(out, resume)
      raise ArgumentError, "#{@target} needs --out FILE" if CONVERTED.include?(@target) && !out
      return unless resume && !(out && streamed?)

      raise ArgumentError, "--resume needs --out FILE.ndjson or FILE.csv (or a GIS format)"
    end

    # The .part file next to out; its fixed name is what lets a later run
    # resume it.
    def part = File.join(File.dirname(File.expand_path(@out)), ".#{File.basename(@out)}.part")

    def add(results, ids)
      return @buffer.zip([results, ids]).each { |list, more| list.concat(more) } unless streamed?

      text = Formats.write(results, @format, ids: ids, store: @store)
      text = text.lines.drop(1).join if @format == :csv
      (@file || @io).write(text)
      (@file || @io).flush
      @done.merge(ids)
    end

    def finish
      if @file
        @file.close
        return convert if CONVERTED.include?(@target)

        File.rename(part, @out)
      elsif !streamed?
        text = Formats.write(@buffer[0], @format, ids: @buffer[1], store: @store)
        return yield(text) if @out

        @io.write(text.end_with?("\n") ? text : "#{text}\n")
      end
    end

    private

    def convert
      GisFormats.convert(part, @out, @target, **@duckdb)
      File.delete(part)
    end

    # NOFOLLOW: a symlink planted at the part's fixed name would otherwise
    # have results written wherever it points.
    def open_part(resume)
      raise ArgumentError, "#{part} is a symlink: remove it" if File.symlink?(part)

      if resume && File.file?(part)
        keep_whole_lines
        rows = written_rows
        @done = Set.new(rows.map(&:first))
        @resumed = [rows.size, rows.count(&:last)]
        @file = File.open(part, File::WRONLY | File::APPEND | File::NOFOLLOW)
      else
        @file = File.open(part, File::WRONLY | File::CREAT | File::TRUNC | File::NOFOLLOW, 0o644)
      end
      # A run killed before its first chunk leaves an empty part: it still needs a header.
      @file.write(Formats.csv_text([Formats::CSV_COLUMNS])) if @format == :csv && File.empty?(part)
    end

    # A crash can cut the last line short: drop it, so its site runs again.
    def keep_whole_lines
      text = File.binread(part)
      return if text.empty? || text.end_with?("\n")

      File.truncate(part, (text.rindex("\n") || -1) + 1)
    end

    # [id, ok?] for each site in the part file. CSV ids come back without
    # the quote that guards a formula-like id (-NxAbc12, @store7).
    def written_rows
      text = File.read(part, encoding: "utf-8")
      if @format == :csv
        header, *rows = Formats.parse_csv(text, max_rows: Float::INFINITY)
        ok = header.to_a.index("ok")
        rows.map { |row| [Formats.csv_value(row.first), ok && row[ok] == "true"] }
      else
        text.each_line.map do |l|
          props = JSON.parse(l)["properties"]
          [props["id"].to_s, props["ok"] == true]
        end
      end
    rescue JSON::ParserError, ArgumentError => e
      raise ArgumentError, "can't resume from #{part}: #{e.message[0, 200]}"
    end

    # Sites done per second and the time left, on a terminal.
    class Progress
      def initialize(total, output: $stderr, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
        @total = total
        @io = output
        @clock = clock
        @start = clock.call
        @done = 0
      end

      def step(count)
        @done += count
        elapsed = @clock.call - @start
        rate = elapsed.positive? ? @done.to_f / elapsed : 0
        left = rate.positive? ? ((@total - @done) / rate).round : 0
        @io.print "\r#{@done}/#{@total} sites (#{@done * 100 / [@total, 1].max}%), " \
                  "#{rate.round(1)}/s, about #{format("%<m>d:%<s>02d", m: left / 60, s: left % 60)} left  "
      end

      def finish = @io.puts
    end
  end
end
