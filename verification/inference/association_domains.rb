# frozen_string_literal: true

require "fileutils"
require_relative "rails_flow"
require File.expand_path("verification/derive/inventory")

root,source,out = ARGV
raise if File.exist?(out)
flow = RailsFlow.new(root,pattern:"test/support/**/*.rb")
models = JSON.parse(File.read("#{root}/.sigfactory/facts.json")).fetch("models")
index = Inventory.index(source)
proof = []
edits = Hash.new { |h,k| h[k] = [] }
interfaces = []
flow.hypotheses.each do |(owner,method),params|
  params.each do |arg,type|
    next unless type.match?(/\A::[\w:]+\z/)
    sites = flow.edges.select { _1[:param] == [owner,method,arg] }
    next unless sites.one?
    path = sites.first[:path]
    n = Prism.parse_file("#{root}/#{path}").value.breadth_first_search do |node|
      node.is_a?(Prism::DefNode) && node.name == method.to_sym && !node.receiver
    end
    next unless n&.body.is_a?(Prism::StatementsNode)
    transfer = n.body.body.first
    next unless transfer.is_a?(Prism::LocalVariableWriteNode) && transfer.name == arg.to_sym
    choice = transfer.value
    next unless choice.is_a?(Prism::OrNode) && choice.right.slice == arg
    second = choice.left
    next unless second.is_a?(Prism::CallNode) && !second.arguments && !second.block
    first = second.receiver
    next unless first.is_a?(Prism::CallNode) && !first.arguments && !first.block && first.receiver&.slice == arg
    model = models.find { "::#{_1['name']}" == type }
    a = model&.fetch("associations")&.find { _1["name"] == first.name.to_s }
    next unless a && a["macro"] == "belongs_to" && !a["optional"] && a["model"]
    target = models.find { _1["name"] == a["model"] }
    b = target&.fetch("associations")&.find { _1["name"] == second.name.to_s }
    next unless b && !b["collection"] && b["model"] == model["name"]
    entries = index[["::#{owner}",:instance,method.to_sym]]
    next unless entries&.one? && entries.first.last.overloads.one?
    file,m = entries.first
    p = m.overloads.first.method_type.type.required_positionals.find { _1.name == arg.to_sym }
    next unless p && p.type.location.source == "untyped"
    interface = "_RequiredAssociation#{proof.size}"
    answer = "(#{type} & ::#{interface})"
    loc = p.type.location
    edits[file] << [loc.start_pos,loc.end_pos,answer]
    interfaces << "interface #{interface}\n  def #{first.name}: () -> ::#{a['model']}\nend\n"
    proof << {sites:,owner:,method:,arg:,type:,answer:,transfer:transfer.slice,first:a,second:b}
  end
end
FileUtils.mkdir_p(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
unless interfaces.empty?
  RBS::Parser.parse_signature(interfaces.join)
  File.open("#{dest}/conditional_associations.rbs","wx") { _1.write(interfaces.join) }
end
edits.each do |file,list|
  text = File.read("#{dest}/#{file}")
  list.sort.reverse_each do |a,b,type|
    raise unless text[a...b] == "untyped"
    text[a...b] = type
  end
  RBS::Parser.parse_signature(text)
  File.write("#{dest}/#{file}",text)
end
File.write("#{out}/associations.json",JSON.pretty_generate({verified:false,proof:,sources:flow.sources,
  requires:["only callers with an actual associated record at first read, including all external inputs",
            "second reader returns nil or the initial nominal model; fallback preserves initial object"],
  exclusions:["unsaved or dangling or hidden parent; belongs_to alone is insufficient"],
  revoke:"invalidate on change to input domain, boot associations, scope, or source"}))
p proof.size
