# frozen_string_literal: true
require_relative "block_instantiation"

module ExitUnionAudit
  module_function
  def atoms(t)
    case t
    when RBS::Types::Union then t.types.flat_map { atoms(_1) }
    when RBS::Types::ClassInstance then [t.to_s.gsub(/(^|\[|, )::/, '\1')]
    else raise "unresolved exit"
    end
  end
  def compare(expected,actual)
    need,got = [expected,actual].map { |list| list.flat_map { atoms(RBS::Parser.parse_type(_1)) }.uniq.sort }
    {missing:need-got,extra:got-need,exact:need==got}
  end
end

if $PROGRAM_NAME==__FILE__
  ledger,delta,out = ARGV
  d = JSON.parse(File.read(ledger))
  origin = d["evidence"].last["origin"]
  state = origin["state"]
  rows = JSON.parse(File.read(delta)).fetch("changes").fetch("result")
  raise unless state["boot"]==d["boot"]
  adapter = origin["exits"]+[origin["exits"].last]
  raise unless state["spans"].size==adapter.size && adapter.size==state["standard_exit"].size
  proof = state["spans"].each_with_index.map do |(name,left,right),i|
    sites = rows.select { |k,_,_| k.drop(1)==[left,right,name] }
    raise unless sites.one?
    k,_,reports = sites.first
    raise unless d["factory_scan"][k.first]==state["source"]
    expected = ["::"+state["standard_exit"][i],adapter[i]]
    raise unless reports.size==2
    checks = reports.map { |kind,_,t| raise unless kind=="typed"; ExitUnionAudit.compare(expected,[t]) }
    {key:k,expected:,reports:,checks:,hold:checks.any? { !_1[:exact] }}
  end
  p proof.map { [_1[:key].last,_1[:checks].first] }
  File.write(out,JSON.generate({boot:d["boot"],ledger:Digest::SHA256.file(ledger).hexdigest,proof:,
    assumes:"Exact rendering check only. Independent normal exits and both providers required. Hold mismatches and all owner-dependent downstream results."}))
end
