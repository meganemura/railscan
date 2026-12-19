# frozen_string_literal: true

# Rebind each proposed exit list to a locked def without calling the proposer.
require_relative "../../lib/sigfactory/bodies"
require_relative "../dependencies/inventory"
require_relative "locations"

module Replay
  TAG = { "self" => ".receiver", "arg:0" => ".argument", "true" => ".yes",
          "false" => ".no", "nil" => ".noneValue" }.freeze

  def self.bind(source, row)
    raise "invalid source" unless Prism.parse(source).success?
    methods = Sigfactory::Bodies.of(source).select { _1.key == row.fetch(:key) }
    raise "ambiguous or missing definition" unless methods.one?
    method = methods.first
    raise "wrong digest" unless method.digest && method.digest == row.fetch(:digest)
    raise "wrong span" unless [method.range.begin, method.range.end].eql?([row.fetch(:start), row.fetch(:stop)])
    raise "wrong name" unless method.key.split("#").last.split("@").first == row.fetch(:name)
    raise "wrong arity flag" unless [true, false].include?(row.fetch(:argument))
    raise "missing exits" unless row.fetch(:exits).is_a?(Array) && !row[:exits].empty?
    line = method.first == method.last ? method.first : method.last - 1
    row.fetch(:exits).each do |entry|
      raise "wrong exit line" unless entry.fetch(:line).eql?(line)
      raise "invalid origin" unless entry.fetch(:value).is_a?(String)
    end
    arguments(source, row)
  end

  def self.checks(lock, cache, rows, members: false)
    raise "no rows" unless rows.is_a?(Array) && !rows.empty?
    packages = Inventory.packages(lock, cache).select { _1[:sha256] }.to_h { [_1.fetch(:id), _1] }
    seen = {}
    locations = {}
    with_members = members || rows.any? { _1.key?(:member) }
    lines = [with_members ? "import MemberBytes" : "import SourceExits", "open Sigfactory.SourceExits"]
    rows.each_with_index do |row, i|
      id, path = row.fetch(:gem), row.fetch(:path)
      package = packages.fetch(id)
      raise "wrong archive" unless package.fetch(:sha256) == row.fetch(:archive_sha256)
      key = [id, path, row.fetch(:key)]
      raise "duplicate subject" if seen.key?(key)
      seen[key] = true
      source = Inventory.ruby_texts(File.join(cache, "#{id}.gem")).fetch(path)
      subject, claim = bind(source, row)
      ops = Locations.confirm(locations[[id, path]] ||= Locations.index(source), row) do |label, words, binder|
        if claim == [".argument"]
          raise "missing compiled parameter" unless binder
          bytes = source.byteslice(row[:start]...row[:stop]).bytes
          name = row[:name].bytes
          lines << "theorem binds_#{i} : bindingCheck #{name} #{bytes} #{binder} = true := by decide +kernel"
          lines << "theorem read_#{i} : operand #{bytes} = #{binder} := (sameBinding binds_#{i}).2"
        end
        if block_given?
          operator = case words[2]
                     when /\A\.branchif / then "or"
                     when /\A\.branchunless / then "and"
                     else words.size == 2 ? "atom" : "unknown"
                     end
          yield row.merge(words:, binder:, operator:, source_sha256: Digest::SHA256.hexdigest(source))
        end
        stream = "[#{words.join(', ')}]"
        lines << "theorem words_#{i} : matchesWords #{subject} #{label} #{stream} = true := by decide +kernel"
        lines << "theorem labelled_#{i} (f : Frame) (v : Value) : Executes #{subject} f v ↔ " \
                 "runWords f 7 #{stream} [] = some v := labelAgreement words_#{i} f v"
        if row.key?(:member) || (with_members && claim.one? && TAG.value?(claim.first))
          text = row.fetch(:member)
          raise "invalid member" unless text.is_a?(String) && claim.one?
          lines << "theorem member_#{i} : acceptsMember #{subject} (#{claim.first}) #{text.bytes} = true := by decide +kernel"
          lines << "theorem typed_#{i} (f : Frame) (v : Value) (h : runWords f 7 #{stream} [] = some v) : " \
                   "Satisfies #{row[:name].bytes} f #{row[:argument]} #{text.bytes} v := " \
                   "machineMember member_#{i} words_#{i} f v h"
        end
      end
      code = "[#{ops.join(', ')}]"
      lines << "theorem code_#{i} : matchesCode #{subject} #{code} = true := by decide +kernel"
      lines << "theorem agrees_#{i} (f : Frame) (v : Value) : Executes #{subject} f v ↔ " \
               "execute f 6 #{code} [] = some v := agreement code_#{i} f v"
      origins = "[#{claim.join(', ')}]"
      lines << "theorem row_#{i} : check #{subject} #{origins} = true := by decide +kernel"
      if claim.one?
        lines << "theorem identity_#{i} (f : Frame) (v : Value) : Executes #{subject} f v ↔ " \
                 "v = Sigfactory.SourceExits.get f (#{claim.first}) := singleton row_#{i} f v"
      else
        lines << "theorem coverage_#{i} (f : Frame) : (∃ v, Executes #{subject} f v) ∧ " \
                 "(∀ v, Executes #{subject} f v → ∃ a ∈ #{origins}, v = Sigfactory.SourceExits.get f a) := sound row_#{i} f"
      end
    end
    lines.join("\n") + "\n"
  end

  # No names, comments or other text from a gem are pasted into Lean.
  def self.arguments(source, row)
    raw = source.byteslice(row.fetch(:start)...row.fetch(:stop))
    claim = row.fetch(:exits).map do |entry|
      value = entry.fetch(:value)
      TAG.fetch(value) { ".field #{value.bytes}" }
    end
    ["#{row.fetch(:name).bytes} #{row.fetch(:argument) ? 'true' : 'false'} #{raw.bytes}", claim]
  end
end

if $PROGRAM_NAME == __FILE__
  require "json"
  require "tmpdir"
  members = !!ARGV.delete("--members")
  snapshot = ENV["SOURCE_EXITS_SNAPSHOT"]
  prepared = []
  reader = ARGV.pop if ARGV.size == 4
  abort "expected lock, cache, evidence and optional complete-inventory reader" unless ARGV.size == 3
  lock, cache, evidence = ARGV
  rows = JSON.parse(File.read(evidence), symbolize_names: true)
  contents = File.read(lock)
  Dir.mktmpdir do |dir|
    if reader
      require_relative "span_coverage"
      SpanCoverage.load_reader(reader)
      SpanCoverage.verify(contents, cache, rows, dir)
    end
    checks = Replay.checks(contents, cache, rows, members:) { |row| prepared << row if snapshot }
    file = File.join(dir, "Checks.lean")
    File.write(file, checks)
    system("lean", "-o", File.join(dir, "SourceExits.olean"), "SourceExits.lean", chdir: __dir__, exception: true)
    if checks.start_with?("import MemberBytes")
      system({ "LEAN_PATH" => dir }, "lean", "-o", File.join(dir, "MemberBytes.olean"),
             "MemberBytes.lean", chdir: __dir__, exception: true)
    end
    system({ "LEAN_PATH" => dir }, "lean", file, chdir: dir, exception: true)
  end
  if snapshot
    raise "missing comparison rows" unless prepared.size == rows.size
    payload = JSON.generate(prepared)
    File.open(snapshot, "wbx") { _1.write(payload) }
    puts "Snapshot SHA-256 #{Digest::SHA256.hexdigest(payload)}"
  end
  puts "Lean checked #{rows.size} definitions and #{rows.count { _1.key?(:member) }} proposed members"
end
