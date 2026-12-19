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
parent=JSON.parse(File.read(base+".json"))
raise unless parent["boot"]==boot
%w[listing stream show].each do |key|
  proof=parent.fetch("ledger").select{|r| r["key"]==key}
  hold << key unless proof.one? && proof.first["blocked"]==false
end
hold << "leaf" unless File.read(base+"/set_book_leaf.rbs").lines.any?{|l| l.include?("def set_leaf:") && l.end_with?(" -> ::Leaf\n")}
templates=facts.fetch("templates").to_h{|t| [t.fetch("path"),t]}
def calls(t, names)
  tree=Prism.parse(t.fetch("code"))
  raise unless tree.success?
  queue=[tree.value]
  found=[]
  until queue.empty?
    n=queue.pop
    queue.concat(n.compact_child_nodes)
    found << n if n.is_a?(Prism::CallNode) && names.include?(n.name)
  end
  found
end
union="(::Page | ::Section | ::Picture)?"
raise unless File.read(base+"/set_book_leaf.rbs").lines.any?{|l| l.include?("def set_leafable:") && l.end_with?(" -> #{union}\n")}
forms=%w[page picture section].flat_map do |noun|
  plural=noun+"s"
  partial=templates.fetch("app/views/#{plural}/_form.html.erb")
  site=calls(partial,[:leafable_edit_form])
  raise unless site.one? && !site.first.receiver && site.first.arguments.arguments.first.slice==noun
  owner="::#{plural.capitalize}Controller"
  raise unless facts["views"].any?{|v| v["owner"]==owner && v["helpers"].include?("LeavesHelper")}
  expected=%w[new edit].map{|a| "app/views/#{plural}/#{a}.html.erb"}
  raise unless partial["rendered_by"].sort==expected.sort
  expected.map do |path|
    parent=templates.fetch(path)
    action=File.basename(path).split(".").first
    raise unless parent["default_render"]==["#{owner}##{action}"]
    matches=calls(parent,[:render]).select do |n|
      args=n.arguments&.arguments
      next unless !n.receiver && args&.size==2 && args.first.is_a?(Prism::StringNode) && args.first.unescaped=="#{plural}/form"
      args.last.elements.map(&:slice)==["book: @book","#{noun}: @#{noun}"]
    end
    raise unless matches.one?
    {path:,action:,partial:partial["path"],offset:matches.first.location.start_offset,
     ivar:"@"+noun,type:action=="new" ? "nil" : union}
  end
end
# Turbo locals are not fully represented by rendered_by. Retain both branches.
items=paths.grep(/\.erb$/).flat_map do |path|
  File.readlines(root+"/"+path).each_with_index.filter_map do |line,i|
    next unless line.match?(%r{"leaves/(edit|leaf)"})
    origin=case line
    when /collection: @leaves, as: :leaf/ then "listing"
    when /turbo_stream\.(replace|append).*locals: \{ leaf: @leaf \}/ then "stream"
    when /render "leaves\/leaf", leaf: @leaf/ then "leaf"
    else raise
    end
    [path,i+1,origin]
  end
end
raise unless items.map(&:last).tally=={"listing"=>1,"stream"=>2,"leaf"=>3}
rbs=File.read(base+"/leaves_helper.rbs")
rows=[["leafable_edit_form","leafable",union,forms,%w[new edit]],
      ["leaf_item_tag","leaf","::Leaf",items,%w[listing stream leaf show]]]
ledger=rows.map do |name,arg,type,edges,deps|
  old="def #{name}: (untyped #{arg},"
  raise unless rbs.include?(old)
  blocked=!(hold & deps).empty?
  rbs.sub!(old,"def #{name}: (#{type} #{arg},") unless blocked
  {name:,arg:,type:,edges:,deps:,blocked:}
end
RBS::Parser.parse_signature(rbs)
FileUtils.cp_r(base,out)
File.write(out+"/leaves_helper.rbs",rbs)
File.write(out+".json",JSON.pretty_generate({boot:,parent:Digest::SHA256.file(base+".json").hexdigest,ledger:,verified:false,rename:false,
  input:Digest::SHA256.file(base+"/leaves_helper.rbs").hexdigest,
  requires:["closed reviewed entries and stable view dispatch","fresh controller; new writes generic ivar only",
    "edit assigns callback result by inflection; no intervening writes","previous listing, stream and update Leaf evidence"],
  invalidate:"regenerate on source, boot, base ledger or API change; withdraw dependent rows on absent route evidence"}))
