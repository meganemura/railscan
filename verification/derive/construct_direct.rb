# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
root,dir = ARGV
src = "#{dir}/keep"
dst = "#{dir}/direct"
raise if File.exist?(dst)
FileUtils.cp_r(src,dst)
plans = Inventory.measure(root,src).filter_map do |r|
  next unless r[:status] == :partial
  owner,kind,name = r[:key]
  raise unless kind == :instance && name == :initialize && r[:types].last == "void"
  body = r[:node].body.body
  if body.all? { Prism::InstanceVariableWriteNode === _1 && Prism::LocalVariableReadNode === _1.value }
    param = body.last.value.name
    i = r[:node].parameters.compact_child_nodes.map(&:name).index(param) or raise
    type = r[:types].fetch(i)
    premise = "normal assignment of #{param}, supplied and default inputs bounded"
  elsif owner == "::Parcel" && r[:body] == "super"
    type = "nil"
    premise = "Data#initialize normal return, forwarded keywords"
  elsif owner == "::TypedId::Type" && r[:body].strip.lines.map(&:strip) == ["@id_class = id_class","super()"]
    type = "nil"
    premise = "ActiveModel::Type::Value#initialize default limit, no arguments"
  else
    raise owner
  end
  path = "#{dst}/#{r[:file]}"
  text = File.read(path)
  decl = r[:decl].sub(/void\z/,"(#{type})")
  raise unless text.sub!(r[:decl],decl)
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  {owner:owner,source:r[:sha],direct:type,requires:premise,decl:decl}
end
raise unless plans.size == 9
File.write("#{dir}/direct.json",JSON.pretty_generate(plans))
