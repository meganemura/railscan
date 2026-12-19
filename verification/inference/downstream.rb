# frozen_string_literal: true

require "fileutils"
require_relative "rails_flow"
require File.expand_path("verification/derive/inventory")

root,source,attributes,out = ARGV
raise if File.exist?(out)
flow = RailsFlow.new(root,pattern: "test/support/**/*.rb")
index = Inventory.index(source)
edits = Hash.new { |h,k| h[k] = [] }
evidence = []
flow.hypotheses.each do |(owner,method),params|
  members = index[["::#{owner}",:instance,method.to_sym]]
  next unless members&.one? && members.first.last.overloads.one?
  file,m = members.first
  m.overloads.first.method_type.type.required_positionals.each do |p|
    type = params[p.name.to_s]
    next unless type && p.type.location.source == "untyped"
    edges = flow.edges.select { _1[:param] == [owner,method,p.name.to_s] }
    # Reassigned formals need a separate transfer proof.
    next if edges.any? do |edge|
      tree = Prism.parse_file("#{root}/#{edge[:path]}").value
      d = tree.breadth_first_search { |n| n.is_a?(Prism::DefNode) && n.name == method.to_sym && !n.receiver }
      !d || d.body.breadth_first_search { |n| n.is_a?(Prism::LocalVariableWriteNode) && n.name == p.name }
    end
    loc = p.type.location
    edits[file] << [loc.start_pos,loc.end_pos,type]
    evidence << {rule:"support inputs",edges:,type:}
  end
end
JSON.parse(File.read(attributes)).each do |attr|
  next unless attr["reads"] && attr["sql"] == "INTEGER"
  next unless Digest::SHA256.file("#{root}/#{attr['path']}").hexdigest == attr.fetch("sha") &&
              Digest::SHA256.file("#{root}/#{attr['cast_file']}").hexdigest == attr.fetch("cast_sha")
  entries = index[["::#{attr.fetch('model')}",:instance,attr.fetch("column").to_sym]]
  next unless entries&.one? && entries.first.last.overloads.one?
  file,m = entries.first
  loc = m.overloads.first.method_type.type.return_type.location
  next unless loc.source == "untyped"
  type = "::#{attr['reads']}#{attr['nullable'] ? '?' : ''}"
  edits[file] << [loc.start_pos,loc.end_pos,type]
  evidence << {rule:"1523 persisted reader",attr:,type:}
end
Inventory.measure(root,source).map { _1.values_at(:path,:file,:key) }.each do |path,file,key|
  next unless key[2] == :initialize
  Prism.parse_file("#{root}/#{path}").value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless "::#{c.constant_path.slice}" == key.first
    c.body.body.grep(Prism::ConstantWriteNode).each do |n|
      v = n.value
      next unless v.is_a?(Prism::CallNode) && v.name == :freeze && v.receiver.is_a?(Prism::HashNode)
      pairs = v.receiver.elements
      next unless pairs.any? && pairs.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::StringNode) && _1.value.is_a?(Prism::IntegerNode) }
      text = File.read("#{source}/#{file}")
      defn = "  #{n.name}: untyped"
      next unless text.lines.count { _1.chomp == defn } == 1
      finish = text.index(defn) + defn.size
      type = "::Hash[::String, ::Integer]"
      edits[file] << [finish-7,finish,type]
      evidence << {rule:"frozen literal",path:,sha:Digest::SHA256.file("#{root}/#{path}").hexdigest,line:n.location.start_line,type:}
    end
  end
end
FileUtils.mkdir_p(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
edits.each do |file,list|
  text = File.read("#{dest}/#{file}")
  list.sort.reverse_each do |a,b,type|
    raise unless text[a...b] == "untyped"
    text[a...b] = type
  end
  RBS::Parser.parse_signature(text)
  File.write("#{dest}/#{file}",text)
end
File.write("#{out}/edges.json",JSON.pretty_generate({verified:false, evidence:, sources:flow.sources,
  requires:["same upstream hypotheses", "all support calls use matching model inputs", "stable frozen constants",
            "stored model branch uses registered codecs, unsaved rows require separate guards"],
  revoke:"recompute on change to sources, schema, inputs, registrations or boot"}))
p evidence.map { _1[:rule] }.tally
