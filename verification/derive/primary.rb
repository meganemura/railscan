# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
require "open3"

root,base,out = ARGV
Dir.mkdir(out)
idx = Inventory.index(base)
facts = "#{root}/.sigfactory/facts.json"
plans = JSON.parse(File.read(facts)).fetch("models").map do |m|
  owner,key = m.fetch_values("name","primary_key")
  raise unless String === key && key.match?(/\A[a-z_]\w*\z/)
  src = File.read("#{root}/#{m.fetch("path")}")
  ast = Prism.parse(src)
  raise unless ast.success?
  explicit = []
  ast.value.breadth_first_search do |n|
    if Prism::CallNode === n && n.name == :primary_key=
      arg = n.arguments.arguments
      raise unless arg.one? && (Prism::StringNode === arg.first || Prism::SymbolNode === arg.first)
      explicit << arg.first.unescaped
    end
    false
  end
  raise if explicit.size > 1
  fields = m.fetch("attributes").map do |a|
    t = a["reads"].to_s.delete_suffix("?")
    if a["name"] == key && a["type"] == "TypedId::Type"
      raise unless key == "id" && src.lines.map(&:strip).include?("Id = Class.new(TypedId)") &&
        src.lines.map(&:strip).include?("attribute :id, Id.type")
      t = "::#{owner}::Id"
    end
    t = "" unless t.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    {name:a["name"],ty:t}
  end
  {owner:owner,key:key,sourceKey:explicit.first,fields:fields,path:m["path"],sha:Digest::SHA256.hexdigest(src)}
end
control = {key:"key",sourceKey:"key",fields:[{name:"id",ty:"::Integer"},{name:"key",ty:"::String"}]}
tests = [control,control.merge(sourceKey:"id"),control.merge(fields:control[:fields].take(1)),
  control.merge(fields:control[:fields]*2)]
file = "#{out}/keys.json"
File.write(file,JSON.generate(plans+tests))
log,status = Open3.capture2("lean","--run","#{__dir__}/Primary.lean",file)
raise log unless status.success?
answers = JSON.parse(log.lines.last)
raise unless answers.pop(4) == ["::String?",nil,nil,nil] && answers.length == plans.length
plans.zip(answers).each do |p,t|
  raise unless t
  ms = idx.fetch(["::#{p[:owner]}",:instance,:id])
  raise unless ms.one? && ms.first.last.overloads.one?
  path,m = ms.first
  loc = m.overloads.first.method_type.type.return_type.location
  p.merge!(file:path,old:loc.source,type:t,start:loc.start_pos,stop:loc.end_pos)
end
dst = "#{out}/sig"
FileUtils.cp_r(base,dst)
plans.group_by { _1[:file] }.each do |path,group|
  text = File.read("#{dst}/#{path}")
  group.sort_by { _1[:start] }.reverse_each { text[_1[:start]..._1[:stop]] = _1[:type] }
  RBS::Parser.parse_signature(text)
  File.write("#{dst}/#{path}",text)
end
File.write("#{out}/proof.json",JSON.pretty_generate(verified:false,facts:Digest::SHA256.file(facts).hexdigest,plans:plans))
puts Inventory.summary(Inventory.measure(root,dst))
