# frozen_string_literal: true
require "json"
require "digest"

# Research sidecar only. Never replace single-pass diagnostics or rename facts.
module PairedOutcomes
  module_function
  def coverage(rows)
    inventory = {}
    rows.each do |r|
      path = r.fetch("path")
      raise "duplicate file" if inventory.key?(path)
      inventory[path] = [r.fetch("sha"),r.fetch("left"),r.fetch("right")]
    end
    inventory
  end

  def index(rows)
    table = {}
    rows.each do |r|
      r.fetch("pairs").each do |span,x,y|
        k = [r.fetch("path"),r.fetch("sha"),*span]
        raise "duplicate" if table.key?(k)
        table[k] = [x,y].map { _1.values_at("kind","method_decls","return_type") }
      end
    end
    table
  end

  def concrete(pair)
    return unless pair.size==2 && pair.uniq.one?
    kind,decls,t = pair.first
    pair.first if kind=="typed" && decls&.any? && t && !t.match?(/\buntyped\b|\Abot\z/)
  end

  def merge(base,arms,expected)
    raise "uncovered outcome" unless arms.keys.sort==expected.sort && expected.uniq.size==expected.size
    raise "different positions" unless arms.values.all? { _1.keys.sort==base.keys.sort }
    out = []
    base.each do |pos,old|
      cases = arms.transform_values { _1.fetch(pos) }
      next if cases.values.all? { _1==old }
      raise "arm lost result" if concrete(old) && cases.values.any? { !concrete(_1) }
      next unless cases.values.all? { concrete(_1) }
      out << {position:pos,before:old,arms:cases,results:cases.values.map { _1.first.last }.uniq,
              kind:old.all? { _1.last=="untyped" } ? "gain" : "changed"}
    end
    out
  end
end

if $PROGRAM_NAME==__FILE__
  out,base,held,*paths = ARGV
  baseline = JSON.parse(File.read(held))
  rows = baseline.fetch("evidence").select { |e| e["origin"].is_a?(Hash) && e["origin"]["held"]==true && e["origin"]["normal"] }
  raise unless rows.one?
  target = rows.first
  expected = target["origin"]["normal"].map { |pair| pair.map { { "int"=>"Integer","float"=>"Float" }.fetch(_1) }.join(",") }
  original = JSON.parse(File.read(base))
  coverage = PairedOutcomes.coverage(original)
  arms = {}
  inputs = [base,held,*paths].to_h { |f| [f,Digest::SHA256.file(f).hexdigest] }
  paths.each_slice(4) do |file,ledger,scarp,steep|
    [scarp,steep].each do |delta|
      d = JSON.parse(File.read(delta))
      raise "unresolved arm" unless %w[errors_added errors_removed held missing added].all? { d.fetch(_1).empty? }
    end
    data = JSON.parse(File.read(ledger))
    e = data.fetch("evidence").find { _1["key"]==target["key"] }
    raise unless e && data.except("evidence")==baseline.except("evidence") &&
      data["evidence"]-[e]==baseline["evidence"]-[target] &&
      e["origin"].except("only_for_checker","held")==target["origin"].except("only_for_checker","held")
    tag = e["origin"].fetch("only_for_checker")
    raise unless tag && e["after"]==target["after"].delete_suffix("::Array[untyped]")+"[::#{tag}, ::#{tag}]"
    key = [tag,tag].join(",")
    raise if arms.key?(key)
    rows = JSON.parse(File.read(file))
    raise "unpaired observations changed" unless PairedOutcomes.coverage(rows)==coverage
    arms[key] = PairedOutcomes.index(rows)
  end
  changes = PairedOutcomes.merge(PairedOutcomes.index(original),arms,expected)
  puts changes.map { |r| [r[:position].last,r[:kind],r[:results]].inspect }
  File.write(out,JSON.pretty_generate({boot:baseline["boot"],inputs:,coverage:Digest::SHA256.hexdigest(JSON.generate(coverage)),key:target["key"],proof:target["origin"],changes:}))
end
