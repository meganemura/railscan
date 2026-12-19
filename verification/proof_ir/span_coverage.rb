# frozen_string_literal: true

# The expected inventory comes from a whole-file Ripper scan of every
# locked lib/ source. Never select its files or ranges from the proposals.
require_relative "../dependencies/inventory"

module SpanCoverage
  READER = "31e12f3314697f8ebd0d2cccd941c014702b6125c7829204d722322f1c83aab7"

  def self.load_reader(path)
    abort "unexpected origin reader" unless Digest::SHA256.file(path).hexdigest == READER
    require File.expand_path(path)
  end

  def self.spans(ranges)
    spans = ranges.sort.map do |range|
      raise "invalid byte offsets" unless range.size == 2 && range.all? { _1.is_a?(Integer) && _1 >= 0 }
      "(#{range.first},#{range.last})"
    end
    "[#{spans.join(',')}]"
  end

  def self.statement(limit, required, offered)
    "Sigfactory.SpanCoverage.check #{limit} 0 #{spans(required)} #{spans(offered)}"
  end

  def self.checks(lock, cache, rows)
    by_file = rows.group_by { _1.values_at(:gem, :path) }
    lines = ["import SpanCoverage", "#print axioms Sigfactory.SpanCoverage.sound"]
    Inventory.packages(lock, cache).each do |pkg|
      raise "unavailable archive #{pkg[:name]}" unless pkg[:sha256]
      id = pkg.fetch(:id)
      Inventory.ruby_texts(File.join(cache, "#{id}.gem")).each do |path, source|
        next unless path.start_with?("lib/")
        expected, reason = OriginReplay.read(source)
        raise "#{id} #{path}: #{reason}" if reason
        submitted = by_file.delete([id, path]) || []
        next if expected.empty? && submitted.empty?
        offered = submitted.map { _1.values_at(:start, :stop) }
        claim = statement(source.bytesize, expected.keys, offered)
        warn "coverage differs in #{id} #{path}" unless expected.keys.sort == offered.sort
        lines << "theorem file_#{lines.length} : #{claim} = true := by decide +kernel"
      end
    end
    raise "proposal outside verified lib files" unless by_file.empty?
    raise "no eligible subjects" if lines.size == 2
    lines.join("\n") + "\n"
  end

  def self.verify(lock, cache, rows, dir)
    File.write(File.join(dir, "Files.lean"), checks(lock, cache, rows))
    system("lean", "-o", File.join(dir, "SpanCoverage.olean"), "SpanCoverage.lean", chdir: __dir__, exception: true)
    system({ "LEAN_PATH" => dir }, "lean", "Files.lean", chdir: dir, exception: true)
    OriginReplay.verify(lock, cache, rows)
  end
end
