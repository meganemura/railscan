# frozen_string_literal: true
require_relative "bridge133"
dir = ARGV.fetch(0)
ledger = JSON.parse(File.read("#{__dir__}/lb133.json")).to_h
file = "#{dir}/predicates/arm0.rbs"
raise unless Bridge133.sha(file) == "e1a2a6dd0791991bd7b28bd3d539b4089425066ff23a00fbc6bdd836cd5fdf7e"
visibility = {}
RBS::Parser.parse_signature(File.read(file)).last.each do |d|
  next if RBS::AST::Declarations::Interface === d
  d.members.each do |m|
    visibility[[d.name.to_s,m.kind.to_s,m.name.to_s]] = m.visibility || :public
  end
end
catalog = {}
%w[requests exits pick keys pairs actions graphs pages nav predicates].each do |stage|
  path = "#{dir}/#{stage}/#{stage == "requests" ? "certificate" : stage == "exits" || stage == "pick" ? "cases" : stage}.json"
  batch = JSON.parse(File.read(path))
  arm = (Array === batch ? batch : batch.fetch("arms")).first
  arm.fetch("actual").each_with_index do |(id,t),i|
    next unless t
    raise unless ledger[i] == t
    key = JSON.parse(id).first
    origin = stage
    origin = "pick" if stage == "pick" && arm.fetch("callers").include?(id)
    next if catalog[i] && origin != "pick"
    next if catalog[i] && !arm.fetch("callers").include?(id)
    catalog[i] = [origin,visibility.fetch(key)]
  end
end
raise unless catalog.keys.sort == ledger.keys.sort
puts JSON.generate(catalog.sort.to_h)
