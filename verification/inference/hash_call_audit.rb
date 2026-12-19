# frozen_string_literal: true
require "json"
require "rbs"

def nullable?(type)
  case type
  when RBS::Types::Optional, RBS::Types::Bases::Nil then true
  when RBS::Types::Union then type.types.any? { nullable?(_1) }
  else false
  end
end
out,variant = ARGV
%w[scarp steep].each do |checker|
  old,new = ["before",variant].map do |mode|
    path = Dir["#{out}/#{checker}-#{mode}/*/report.json"].max_by { File.basename(File.dirname(_1)).to_i }
    data = JSON.parse(File.read(path))
    raise unless data["state"] == data["updated"]
    data
  end
  a,b = [old,new].map { _1.fetch("positions") }
  raise unless a.map(&:first).tally == b.map(&:first).tally
  known = a.select { _1[1] == "typed" }.map(&:first)
  added = b.select { _1[1] == "typed" && !known.include?(_1.first) }
  terms = new["evidence"].find { _1["group"] == "hash_bound" }.fetch("origins").flat_map { _1["terms"] }
  # On an absent key the assignment expression returns nil regardless of
  # what a setter returns. Preserve raw checker output for comparison.
  risks = terms.filter_map do |term|
    site,_,_,type = term["hit"]
    next unless site.last == "[]" && term["rhs"].end_with?("?") && !nullable?(RBS::Parser.parse_type(type))
    setters = added.select do |(path,start,_,name),*|
      path == site.first && start["line"] == site[1]["line"] && name == "#{term["attr"]}="
    end
    {lookup:term["hit"],setter:setters,normal_rhs:term["rhs"],requires:"present key or compatible default for non-nil result"}
  end
  uncertain = risks.flat_map { _1[:setter] }
  concrete = added.reject { |row| uncertain.include?(row) || row.last == "top" || row.last.start_with?("<%") }
  report = {checker:,added:,risks:,concrete:,verified:false}
  File.open("#{out}/#{checker}-#{variant}-calls.json","wx") { _1.write(JSON.pretty_generate(report)) }
  p [checker,added.size,risks.size,uncertain.size,concrete.size]
end
