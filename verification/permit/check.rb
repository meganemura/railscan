# frozen_string_literal: true

# Provisional wire adapter. Never infer a positive fact from a missing key.
require "json"
require "rbs"
require "tmpdir"

module PermitCheck
  NEEDS = %w[activeContract exactDefinition completeReceivers ordinaryParams
             setter initialize helper permit filters factoryClass freshAllocation
             permitBang stable noRefinement symbolsOnly directReturn noUntyped ordinaryEntry].freeze

  def self.id(value)
    raise "invalid identifier" unless value.is_a?(String) && /\A[A-Za-z0-9_.:-]+\z/.match?(value)
    value.dump
  end

  def self.path(p)
    write = p.fetch("write")
    raise "unknown write" unless %w[literal external callback].include?(write)
    "⟨#{id(p.fetch('site'))}, .#{write}⟩"
  end

  def self.scope(obj)
    owner, caller = obj.fetch_values("owner", "caller")
    raise "invalid owner" unless /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(owner)
    raise "invalid caller" unless /\A[a-z_]\w*\z/.match?(caller)
    "#{id(owner)}, #{id(caller)}"
  end

  def self.render(demand, rows, rbs)
    raise "bad demand" unless demand.keys.sort == %w[caller owner paths]
    paths = demand.fetch("paths")
    raise "bad paths" unless paths.all? { _1.keys.sort == %w[site write] }
    raise "bad witnesses" unless rows.all? { _1.keys.sort == %w[caller facts owner site write] }
    ids = paths.map { _1.fetch("site") }
    raise "duplicate path" unless ids.uniq == ids
    raise "duplicate witness" unless rows.map { _1.fetch("site") }.uniq.size == rows.size
    subject = "⟨#{scope(demand)}, [#{paths.map { path(_1) }.join(', ')}]⟩"
    witnesses = rows.map do |row|
      facts = row.fetch("facts")
      raise "unknown fact" unless facts.is_a?(Hash) && (facts.keys - NEEDS).empty?
      proved = NEEDS.select { |key| facts[key] == "proved" }.map { ".#{_1}" }
      "⟨#{scope(row)}, #{path(row)}, [#{proved.join(', ')}]⟩"
    end
    raise "invalid RBS bytes" unless /\A[ A-Za-z0-9_():>\n-]+\z/.match?(rbs)
    RBS::Parser.parse_signature(rbs)
    "accepts #{subject} [#{witnesses.join(', ')}] #{rbs.dump}"
  end

  def self.check(lines)
    Dir.mktmpdir do |dir|
      env = { "LEAN_PATH" => dir }
      system(env, "lean", "-o", File.join(dir, "Permit.olean"), "Permit.lean", chdir: __dir__, exception: true)
      system(env, "lean", "Omission.lean", chdir: __dir__, exception: true)
      system(env, "lean", "Visibility.lean", chdir: __dir__, exception: true)
      system(env, "lean", "State.lean", chdir: __dir__, exception: true)
      system(env, "lean", "-o", File.join(dir, "Controls.olean"), "Controls.lean", chdir: __dir__, exception: true)
      File.write(File.join(dir, "Cases.lean"), ["import Controls", "open Permit", *lines].join("\n"))
      system(env, "lean", "Cases.lean", chdir: dir, exception: true)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  demand, rows, member = ARGV
  term = PermitCheck.render(JSON.parse(File.read(demand), allow_duplicate_key: false),
                            JSON.parse(File.read(rows), allow_duplicate_key: false), File.binread(member))
  PermitCheck.check(["theorem checked : #{term} = true := by decide +kernel",
                     "#check fun (w : World Nat) => sound w checked"])
end
