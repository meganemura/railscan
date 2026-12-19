# frozen_string_literal: true

require "json"
require "rbs"
require_relative "../permit/check"

# A strict, single-caller wire format. Files are independently supplied.
# No boot observation is a proof. Each positive remains conditional.
module Wire
  OWNER = "PermitPathController"
  CALLER = "known_hash"
  RBS_TEXT = "class #{OWNER}\n  def #{CALLER}: () -> ::ActionController::Parameters\nend\n"

  def self.read(path)
    JSON.parse(File.binread(path), allow_duplicate_key: false)
  end

  def self.fields(hash, keys)
    raise "unsupported fields" unless hash.is_a?(Hash) && hash.keys.sort == keys.sort
  end

  def self.origin(o)
    fields(o, %w[site write caller_sha helper_sha install clean permit context reach])
    hashes = o.fetch_values("caller_sha", "helper_sha").map do |sha|
      raise "bad digest" unless /\A[0-9a-f]{64}\z/.match?(sha)
      sha.dump
    end
    spans = o.fetch_values("install", "clean", "permit").map do |span|
      raise "bad span" unless (span in [Integer, Integer])
      a, b = span
      raise "invalid interval" unless a >= 0 && a < b
      "(#{a}, #{b})"
    end
    reach = o.fetch("reach")
    raise "bad reachability" unless %w[live dead unknown].include?(reach)
    parts = [PermitCheck.path(o), *hashes, *spans, PermitCheck.id(o.fetch("context")), ".#{reach}"]
    "⟨#{parts.join(', ')}⟩"
  end

  def self.term(inputs, proposal, rbs)
    fields(proposal, %w[listed rows])
    list = ->(xs) { "[#{xs.map { origin(_1) }.join(', ')}]" }
    rows = proposal.fetch("rows").map do |row|
      fields(row, %w[origin proved])
      o = row.fetch("origin")
      names = row.fetch("proved")
      raise "unknown proof" unless names.is_a?(Array) && (names - PermitCheck::NEEDS).empty?
      needs = names.map { ".#{_1}" }.join(", ")
      "⟨#{origin(o)}, ⟨#{OWNER.dump}, #{CALLER.dump}, #{PermitCheck.path(o)}, [#{needs}]⟩⟩"
    end
    raise "unsupported member" unless rbs == RBS_TEXT
    RBS::Parser.parse_signature(rbs)
    "check #{OWNER.dump} #{CALLER.dump} #{list.call(inputs)} #{list.call(proposal.fetch('listed'))} [#{rows.join(', ')}] #{rbs.dump}"
  end
end

if $PROGRAM_NAME == __FILE__
  inputs, proposal, rbs = ARGV
  term = Wire.term(Wire.read(inputs), Wire.read(proposal), File.binread(rbs))
  puts "import Inventory", "open Permit.Inventory",
       "theorem wireOK : #{term} = true := by decide +kernel",
       "#check fun {V : Type} (w : Permit.World V) => derive (w := w) wireOK"
end
