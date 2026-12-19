# frozen_string_literal: true

# Cross-check two-field rows with independently supplied models.
require "json"
require "tmpdir"
require_relative "replay"

lock_path, cache, evidence, peer, reader = ARGV
lock = File.read(lock_path)
model = File.binread(peer)
abort "unexpected ExitEquations model" unless Digest::SHA256.hexdigest(model) ==
  "1ceafc8608c57c8de2793f79234ec605d4013fefe1ed5e445fe65fb2875056a4"
require_relative "span_coverage"
SpanCoverage.load_reader(reader)

rows = JSON.parse(File.read(evidence), symbolize_names: true).select { _1.fetch(:exits).size == 2 }
OriginReplay.verify(lock, cache, rows)
tests = ["import ExitEquations", Replay.checks(lock, cache, rows)]
rows.each do |row|
  archive = File.join(cache, "#{row.fetch(:gem)}.gem")
  source = Inventory.ruby_texts(archive).fetch(row.fetch(:path))
  subject, origins = Replay.bind(source, row)
  abort "expected two distinct fields" unless origins.uniq.size == 2 &&
    row[:exits].all? { _1[:value].match?(/\A@[a-z_]+\z/) }
  required = row[:exits].map { _1[:value] }
  # Full evidence has to pass both the Ripper and Lean source readers.
  tests << "example : Sigfactory.ExitEquations.covers #{required.inspect} #{required.inspect} = true := by decide +kernel"
  begin
    OriginReplay.verify(lock, cache, [row.merge(exits: row[:exits].take(1))])
    abort "reader accepted a missing origin"
  rescue RuntimeError => e
    raise unless e.message.start_with?("source mismatch:")
  end
  tests << "example : Sigfactory.ExitEquations.covers #{required.inspect} #{required.take(1).inspect} = false := by decide +kernel"
  tests << "example : check #{subject} [#{origins.first}] = false := by decide +kernel"
  ops = Locations.confirm(Locations.index(source), row) do |label, words|
    wrong = words.map { _1.start_with?(".branch") ? ".branchif [0]" : _1 }
    tests << "example : matchesWords #{subject} #{label} [#{wrong.join(', ')}] = false := by decide +kernel"
  end
  abort "expected a short circuit" unless ops[2]&.start_with?(".jumpIf ")
  ops[2] = ops[2].sub(/true|false/) { _1 == "true" ? "false" : "true" }
  tests << "example : matchesCode #{subject} [#{ops.join(', ')}] = false := by decide +kernel"
end
Dir.mktmpdir do |dir|
  File.write(File.join(dir, "ExitEquations.lean"), model)
  File.write(File.join(dir, "Checks.lean"), tests.join("\n"))
  FileUtils.cp(File.join(__dir__, "SourceExits.lean"), dir)
  %w[SourceExits ExitEquations].each do |name|
    system("lean", "-o", "#{name}.olean", "#{name}.lean", chdir: dir, exception: true)
  end
  system({ "LEAN_PATH" => dir }, "lean", "Checks.lean", chdir: dir, exception: true)
end
puts "#{rows.size} pairs: full accepted, missing second and inverted jump and wrong label rejected"
