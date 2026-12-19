# frozen_string_literal: true
require_relative "inventory"
require "open3"

root,input,out = ARGV
Dir.mkdir(out)
base = JSON.parse(File.read("#{input}/cases.json")).first
rows = Inventory.sources(root)
ids = rows.flat_map do |r|
  (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) }
end
raise unless ids == base["actual"].map(&:first)
schema = File.read("#{root}/db/schema.rb")
tables = schema.scan(/^  create_table "keystores".*?^  end$/m)
raise unless tables.one?
table = tables.first
raise unless table.match?(/^    t.string "key",/) && table.match?(/^    t.bigint "value"$/)
callee = rows.select { _1[:key] == ["::Keystore",:singleton,:value_for] }
raise unless callee.one? && callee.first[:params] == ["key"] &&
  callee.first[:body] == "where(key: key).pick(:value)" &&
  File.read("#{root}/#{callee.first[:path]}").start_with?("class Keystore < ApplicationRecord\n")
slots = ids.select { JSON.parse(_1).first == ["::Keystore","singleton","value_for"] }
calls = []
callers = []
rows.each do |r|
  r[:node].body&.breadth_first_search do |n|
    if Prism::CallNode === n && n.name == :value_for && n.receiver&.slice == "Keystore"
      raise if n.safe_navigation? || n.block || !n.arguments&.arguments&.one?
      arg = n.arguments.arguments.first
      raise unless Prism::InterpolatedStringNode === arg || Prism::StringNode === arg
      calls << [r[:path],r[:sha],n.location.start_offset,arg.type]
      if r[:body] == "#{n.slice}.to_i" && r[:params].empty?
        callers << JSON.generate([*r.values_at(:key,:path,:sha,:site),0])
      end
    end
    false
  end
end
raise if callers.empty?
base["available"].delete("IntegerProtocol.to_i") or raise
base["actual"].zip(base["exits"]).each do |pair,xs|
  next unless xs.include?("IntegerProtocol.to_i")
  raise unless callers.include?(pair.first)
  pair[1] = nil
end
deps = %w[schema where pick dispatch Integer.to_i NilClass.to_i]
chain = {base:base,argument:slots.fetch(0),result:slots.fetch(1),column:"bigint",keyType:"string",
  args:calls.map { "string" },calls:calls,callers:callers,schema_sha:Digest::SHA256.hexdigest(schema)}
lines = File.read("#{input}/combined0.rbs").lines.each_slice(3).to_a
raise unless lines.size == base["actual"].count(&:last) + callers.size
batches = [nil,*deps].map.with_index do |withdraw,i|
  text = lines.reject do |decl|
    withdraw && callers.any? do |id|
      owner,_,name = JSON.parse(id).first
      decl.first.strip == "class #{owner}" && decl[1].include?("def #{name}:")
    end
  end.join
  unless %w[schema where pick dispatch].include?(withdraw)
    text += "class ::Keystore\n  def self.value_for: (::String) -> ::Integer?\nend\n"
  end
  File.write("#{out}/arm#{i}.rbs",text)
  index = {}
  RBS::Parser.parse_signature(text).last.each do |d|
    raise unless d.members.one?
    m = d.members.first
    k = [d.name.to_s,m.kind.to_s,m.name.to_s]
    raise if index.key?(k) || !m.overloads.one?
    mt = m.overloads.first.method_type
    raise if mt.block
    f = mt.type
    raise unless f.param_to_s.empty? || (k == JSON.parse(slots.first).first && f.param_to_s == "::String")
    index[k] = f.required_positionals.map { _1.type.to_s } + [f.return_type.to_s]
  end
  actual = ids.map do |id|
    k,_,_,_,slot = JSON.parse(id)
    [id,index[k]&.fetch(slot)]
  end
  raise unless actual.count(&:last) == index.values.sum(&:size)
  p [withdraw,actual.count(&:last),index.size]
  chain.merge(dependencies:deps-[withdraw],actual:actual)
end
first = batches.first
cases = batches + [first.merge(column:"string"),first.merge(args:["unknown"]),
  first.merge(dependencies:deps-["NilClass.to_i"]),first.merge(actual:first[:actual].reverse)]
path = "#{out}/cases.json"
File.write(path,JSON.generate(cases))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"pick")
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*7+[false]*4
p calls.size
puts log.lines.last
