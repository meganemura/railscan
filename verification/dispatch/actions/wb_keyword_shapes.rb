require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
facts=JSON.parse(File.read(full+"/facts.json"))
rules={
 arrangement_tag:["arrangement_helper",1,{class: :string_node}],
 leafable_edit_form:["leaves_helper",3,{id: :string_node}],
 auto_submit_form_with:["forms_helper",1,{method: :symbol_node}],
 markdown_area:[nil,1,{toolbar: :string_node,required: :true_node,autofocus: :true_node,class: :string_node}]
}
edges=Hash.new{|h,k|h[k]=[]}
facts.fetch("templates").each do |t|
  next unless t["code"] && rules.keys.any?{|k|t["code"].include?(k.to_s)}
  tree=Prism.parse(t["code"])
  raise unless tree.success?
  todo=[tree.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && rules.key?(n.name)
    raise unless n.receiver&.slice==(n.name==:markdown_area ? "form" : nil)
    kw=n.arguments.arguments.last
    raise unless Prism::KeywordHashNode===kw
    pairs=kw.elements.map do |a|
      raise unless Prism::AssocNode===a && Prism::SymbolNode===a.key
      [a.key.unescaped.to_sym,a.value.type]
    end
    raise unless pairs.to_h==rules[n.name].last && pairs.size==pairs.to_h.size
    edges[n.name]<<{path:t["path"],offset:n.location.start_offset,pairs:,absent:[:data,:value]-pairs.map(&:first)}
  end
end
FileUtils.cp_r(base,out)
rules.each do |name,(file,count,shape)|
  raise unless edges[name].size==count
  next if file.nil? || hold.include?(name.to_s)
  type={string_node:"::String",symbol_node:"::Symbol"}.fetch(shape.values.fetch(0))
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  raise unless rbs.sub!(/^  def #{name}: .*$/){|s|s.sub("**untyped","**#{type}") or raise}
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
models=facts["models"].select{|m| %w[Page Picture Section].include?(m["name"])}
states=models.to_h{|m| [m["name"],m["associations"].any?{|a|a["name"]=="markdown_body" && a["model"]=="ActionText::Markdown"}]}
raise unless states=={"Page"=>true,"Picture"=>false,"Section"=>false}
File.write(out+".json",JSON.pretty_generate({boot:,hold:,edges:,states:,verified:false,rename:false,
  requires:["closed reviewed template entries, no dynamic calls","unchanged keyword forwarding, no alias writes before deletion","stable reflection and generated method lookup"],
  unknown:"model identity not implied by template name; absence applies only to exact keyword maps",
  invalidate:"recompute on template, receiver, boot or forwarding changes; HOLD individual method"}))
