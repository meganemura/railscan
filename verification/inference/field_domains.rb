# frozen_string_literal: true

require "fileutils"
require File.expand_path("verification/derive/inventory")

# From a solved input to all matching ivar slots. Read the complete source
# population rather than using the first syntactic assignment.
root,source,out = ARGV
raise if File.exist?(out)
rows = Inventory.measure(root,source)
variables = JSON.parse(File.read("#{root}/.sigfactory/results.json")).fetch("variables")
index = Inventory.index(source)
edits = Hash.new { |h,k| h[k] = [] }
proof = []
variables.each do |v|
  next if v["type"]
  owner,name = v.values_at("owner","name")
  found = []
  rows.select { _1[:key].first == owner }.each do |row|
    row[:node].breadth_first_search do |n|
      if (Prism::InstanceVariableWriteNode === n || Prism::InstanceVariableOrWriteNode === n) && n.name.to_s == name
        found << [row,n]
      end
      false
    end
  end
  next unless found.one?
  row,n = found.first
  next unless row[:node].body.body.include?(n)
  f = row[:member].overloads.first.method_type.type
  if row[:key][1..] == [:instance,:initialize] && n.value.is_a?(Prism::LocalVariableReadNode)
    arg = n.value.name
    pos = (f.required_positionals + f.optional_positionals).find { _1.name == arg }
    t = (pos || f.required_keywords[arg] || f.optional_keywords[arg])&.type
    next unless t && Inventory.concrete?(t.to_s)
    type = t.to_s
    slot = name
  elsif row[:key][1] == :singleton && n.is_a?(Prism::InstanceVariableOrWriteNode) && row[:node].body.body.one? &&
        n.value.is_a?(Prism::CallNode) && n.value.name == :new && Inventory.concrete?(f.return_type.to_s)
    type = "(#{f.return_type})?"
    slot = "self.#{name}"
    arg = nil
  else
    next
  end
  file = row[:file]
  source_text = File.read("#{source}/#{file}")
  headers = source_text.enum_for(:scan,/^class #{Regexp.escape(owner)}(?: < [^\n]+)?$/).map { Regexp.last_match.end(0) }
  next unless headers.one? && !source_text.include?("#{slot}:")
  edits[file] << [headers.first,headers.first,"","\n  #{slot}: #{type}"]
  reader = name.delete_prefix("@")
  declared = File.readlines("#{root}/#{row[:path]}").any? { _1.strip == "attr_reader :#{reader}" }
  signature = index[[owner,:instance,reader.to_sym]]
  projected = false
  if !type.include?("singleton(") && declared && signature&.one? && signature.first.first == file && signature.first.last.overloads.one?
    loc = signature.first.last.overloads.first.method_type.type.return_type.location
    if loc.source == "untyped"
      answer = type.include?(" | ") ? "(#{type})" : type
      edits[file] << [loc.start_pos,loc.end_pos,loc.source,answer]
      projected = true
    end
  end
  proof << {owner:,slot:,arg:,type:,projected:,site: n.location.start_line, source: row[:sha], upstream: row[:decl]}
end
FileUtils.mkdir_p(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
edits.each do |file,list|
  path = "#{dest}/#{file}"
  text = File.read(path)
  list.sort.reverse_each do |a,b,old,new_text|
    raise unless text[a...b] == old
    text[a...b] = new_text
  end
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
p [variables.size,proof.size,proof.count { _1[:projected] }]
File.write("#{out}/fields.json",JSON.pretty_generate({
  proof:, verified:false, total:variables.size,
  requires:["inherited input contracts valid", "complete writer set, including dynamically generated and external writes",
            "construction dominates instance reads; readers match source and dispatch is stable",
            "memoized singleton cache initialized only by the declared constructor"],
  revoke:"discard on any upstream or writer change"
}))
