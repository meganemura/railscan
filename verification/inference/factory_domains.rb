# frozen_string_literal: true

# Information hiding for a class object: expose the calls it supports,
# not a claim about the precise class used by an instance_of? test.
require "fileutils"
require File.expand_path("verification/derive/inventory")

root,fields,source,dest = ARGV
raise if File.exist?(dest)
rows = Inventory.measure(root,source)
index = Inventory.index(source)
vars = JSON.parse(File.read(fields)).fetch("proof")
FileUtils.mkdir_p(dest)
target = "#{dest}/sig"
FileUtils.cp_r(source,target)
proof = []
patches = Hash.new { |h,k| h[k] = [] }
contracts = []
vars.each do |v|
  match = /\Asingleton\((::[\w:]+)\)\z/.match(v.fetch("type"))
  next unless match && !v["projected"]
  klass = match[1]
  reader = v["slot"].delete_prefix("@")
  owner = v["owner"]
  init = rows.find { _1[:key] == [owner,:instance,:initialize] }
  next unless init && init[:sha] == v.fetch("source")
  next unless File.readlines("#{root}/#{init[:path]}").any? { _1.strip == "attr_reader :#{reader}" }
  entries = index[[owner,:instance,reader.to_sym]]
  next unless entries&.one? && entries.first.last.overloads.one?
  path,m = entries.first
  loc = m.overloads.first.method_type.type.return_type.location
  next unless loc.source == "untyped"
  # Restrict to an explicit, solved unary class indexer in this same app.
  maker = rows.find { _1[:key] == [klass,:singleton,:[]] }
  next unless maker && maker[:types].length == 2 && maker[:types].all? { Inventory.concrete?(_1) }
  next unless maker[:node].parameters.requireds.one? && maker[:body] == "new(#{maker[:params].first})"
  uses = []
  rows.select { _1[:key].first == owner }.each do |r|
    r[:node].breadth_first_search do |n|
      if n.is_a?(Prism::CallNode) && n.receiver&.slice == reader && n.name == :[]
        uses << [r[:path],r[:sha],n.location.start_line,n.slice]
      end
      false
    end
  end
  next if uses.empty?
  name = "_ConditionalFactory#{proof.length}"
  input,output = maker[:types]
  contracts << "interface #{name}\n  def []: ((#{input})) -> (#{output})\nend\n"
  answer = "(::Class & ::#{name})"
  patches[path] << [loc.start_pos,loc.end_pos,answer]
  proof << {v:,reader:,maker:maker[:decl],sha:maker[:sha],uses:,answer:,
            requires:["all assignment and constructor premises hold","ordinary class object with compatible inherited indexer",
                      "class membership can fail even for instances of the base class"]}
end
patches.each do |file,edits|
  text = File.read("#{target}/#{file}")
  edits.sort.reverse_each do |a,b,value|
    raise unless text[a...b] == "untyped"
    text[a...b] = value
  end
  RBS::Parser.parse_signature(text)
  File.write("#{target}/#{file}",text)
end
unless contracts.empty?
  file = "#{target}/conditional_factory.rbs"
  raise if File.exist?(file)
  RBS::Parser.parse_signature(contracts.join)
  File.write(file,contracts.join)
end
File.write("#{dest}/factory.json",JSON.pretty_generate({verified:false,proof:,revoke:"discard if any input, reader or indexer changes"}))
puts proof.size
