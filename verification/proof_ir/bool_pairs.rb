# frozen_string_literal: true

# Pair selection is diagnostic only. Rebind both endpoints independently.
require_relative "replay"
require "json"

module BoolPairs
  def self.checks(lock, cache, rows, pairs)
    index = rows.group_by { _1.fetch(:key) }
    packages = Inventory.packages(lock, cache).to_h { [_1.fetch(:id), _1] }
    lines = ["import BoolFrontier", "open Sigfactory.SourceExits"]
    locations = {}
    pairs.each_with_index do |pair, i|
      path = pair.fetch(:path)
      raise "invalid path" unless path.size >= 2 && path.uniq == path &&
                                  [path.first, path.last] == pair.fetch_values(:child, :parent)
      subjects = path.map do |key|
        matches = index.fetch(key)
        raise "ambiguous key" unless matches.one?
        matches.first
      end
      row = subjects.first
      name, arg = row.fetch_values(:name, :argument)
      bodies = subjects.map do |item|
        raise "different call shape" unless item.fetch_values(:name, :argument) == [name, arg]
        id, path = item.fetch_values(:gem, :path)
        digest = packages.fetch(id).fetch(:sha256)
        raise "archive mismatch" unless digest && item.fetch(:archive_sha256) == digest
        source = Inventory.ruby_texts(File.join(cache, "#{id}.gem")).fetch(path)
        _, claim = Replay.bind(source, item)
        raise "expected literal" unless [[".yes"], [".no"]].include?(claim)
        raw = source.byteslice(item[:start]...item[:stop]).bytes
        body = nil
        Locations.confirm(locations[[id, path]] ||= Locations.index(source), item) do |label, words, _|
          body = "⟨#{raw}, #{claim.first}, #{label}, [#{words.join(', ')}]⟩"
        end
        body || raise("unconfirmed code")
      end
      member = "def #{name}: (#{arg ? 'top' : ''}) -> bool".bytes
      tree = bodies.reverse.reduce(nil) { |rest, body| rest ? ".optionalHit #{body} (#{rest})" : ".last #{body}" }
      lines << "def pair#{i} : Frontier := #{tree}"
      lines << "theorem checked#{i} : boolOK #{name.bytes} #{arg} pair#{i} = true := by decide +kernel"
      lines << "theorem result#{i} (chain : List Slot) (h : Realizes #{arg} pair#{i} chain) (f : Frame) : " \
               "(∃ v, Send #{arg} f chain v) ∧ ∀ v, Send #{arg} f chain v → " \
               "#{member} = boolMember #{name.bytes} #{arg} ∧ ∃ t, v = Value.boolean t := " \
               "boolSound checked#{i} h rfl f"
    end
    raise "no pairs" if pairs.empty?
    lines.join("\n")
  end
end

if $PROGRAM_NAME == __FILE__
  lock, cache, rows, pairs = ARGV
  load_rows = ->(path) { JSON.parse(File.binread(path), symbolize_names: true) }
  evidence = load_rows.call(rows)
  index = evidence.group_by { _1.fetch(:key) }
  selected = load_rows.call(pairs).select do |pair|
    pair.fetch(:path)&.all? do |key|
      group = index.fetch(key)
      group.one? && [%w[true], %w[false]].include?(group.first.fetch(:exits).map { _1.fetch(:value) })
    end
  end
  puts BoolPairs.checks(File.read(lock), cache, evidence, selected)
end
