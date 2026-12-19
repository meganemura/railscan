# frozen_string_literal: true
require_relative "slot_roots"
module ConstructorRoots
  module_function
  def classify(owner,positions,evidence)
    calls = positions.select { _1.first.last == "new" }
    exact = []
    blockers = []
    partitioned = []
    calls.each do |site|
      (path,start,_,_),kind,decls,_ = site
      if kind == "typed" && decls&.one? && decls.first.match?(/\A::[\w:]+\.new\z/)
        exact << site if decls.first == "#{owner}.new"
        next
      end
      hits = evidence.select { |e| e["call"].values_at("path","line","kind") == [path,start["line"],kind] }
      distinct = calls.one? { |(file,pos,*),*| file == path && pos["line"] == start["line"] }
      if distinct && hits.one? && hits.first["hosts"]&.any? && !hits.first["hosts"].include?(owner.delete_prefix("::"))
        partitioned << hits.first
      else
        blockers << site
      end
    end
    reason = if blockers.any?
      "unresolved"
    elsif exact.empty?
      "no observed constructor"
    else
      "observed constructor"
    end
    {reason:,exact:,blockers:,partitioned:}
  end

  def build(root,dir,hosts)
    data = SlotRoots.build(root,dir)
    report = JSON.parse(File.read("#{dir}/report.json"))
    witnesses = report.fetch("evidence").select { _1.key?("partition") }
    snapshot = JSON.parse(File.read(hosts))
    raise "stale boot" unless witnesses.one? && witnesses.first.fetch("boot") == Digest::SHA256.file(hosts).hexdigest &&
      snapshot.fetch("facts") == report["facts_sha"]
    proof = witnesses.first
    data[:slots].each do |slot|
      next unless slot[:key].last == :initialize && slot[:why].start_with?("arg:")
      slot[:constructor] = classify(slot[:key].first,report["positions"],proof["partition"])
    end
    data.merge(boot:proof["boot"],requires:proof["requires"],constructor_counts:data[:slots].filter_map { _1.dig(:constructor,:reason) }.tally)
  end
end
if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ConstructorRoots.build(*ARGV))
end
