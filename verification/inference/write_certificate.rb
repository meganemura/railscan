# frozen_string_literal: true
require "json"
require_relative "tx_normal"
require_relative "write_effect"

module WriteCertificate
  module_function

  def replay(sample)
    a,b,c = sample
    source = a.fetch("source")
    boot = a.fetch("boot")
    raise unless boot.match?(/\A[0-9a-f]{64}\z/)
    states = [a.fetch("before"),b.fetch("mid"),c.fetch("after")]
    raise unless states.all? { _1.fetch("failed").empty? } && states.map { _1.fetch("diagnostics") }.uniq.one?
    traces = states.map { |s| s.fetch("calls").map { _1.transform_keys(&:to_sym) } }
    proofs = traces.map { WriteEffect.project(source,"Coupon",_1,boot) }
    raise unless proofs.uniq.one?
    artifact = c.fetch("candidate")
    rows = %i[explain explain_text].map do |name|
      expected = JSON.parse(JSON.generate(proofs.first.fetch(name)))
      raise unless c.fetch("proof").fetch(name.to_s) == expected
      signature = artifact.lines.grep(/^  def #{name}: /)
      raise unless signature.one?
      generic = name == :explain
      contract = generic ? "[Result] (Result raw) ?{ (?) -> untyped } -> (Result)" : "() ?{ (?) -> untyped } -> (::String)"
      raise unless signature.first.strip == "def #{name}: #{contract}"
      edges = expected.fetch("deps")
      helper = edges.last
      raise unless helper.dig("effects","@issue_reason","argument") == 0
      raise unless expected["parameter"] == (generic ? "raw" : nil)
      raise unless expected["normal"] == [generic ? "Result" : "::String"]
      {method:name,contract:,actual:generic ? :parameter : :string_literal,
       store:helper.fetch("effects"),reader:"@issue_reason",dispatch:edges.take(edges.size-1),heap:expected["heap"],
       requires:[helper.fetch("requires"),expected.fetch("requires")]}
    end
    names = %w[reason_length reason_number]
    changes = names.map do |name|
      values = states.map do |s|
        matches = s.fetch("results").select { _1["name"] == name }
        raise unless matches.one?
        matches.first.fetch("body")
      end
      raise unless values == ["untyped","untyped","::Integer"]
      [name,values]
    end
    sites = traces.map do |trace|
      calls = trace.select { _1[:line] == 185 && _1[:name].to_s == "size" }
      raise unless calls.one?
      calls.first.values_at(:kind,:reached)
    end
    raise unless sites == [["untyped",[]],["untyped",[]],["typed",["::String#size"]]]
    {status:"conditional",boot:,source:Digest::SHA256.hexdigest(source),
     rbs:Digest::SHA256.hexdigest(artifact),rows:,changes:,size:sites,global_field:false}
  end

  def pair(files)
    raise unless files.size == 2
    inputs = files.map { |file| File.readlines(file).grep(/^\{/).map { JSON.parse(_1) } }
    pair = inputs.map { replay(_1) }
    raise unless pair.uniq.one?
    pair.first
  end
end

puts JSON.generate(WriteCertificate.pair(ARGV)) if $PROGRAM_NAME == __FILE__
