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
templates=JSON.parse(File.read(full+"/facts.json")).fetch("templates")
sites=[]
templates.each do |t|
  next unless t["code"]&.match?(/markdown_area|house_toolbar/)
  tree=Prism.parse(t["code"])
  raise unless tree.success?
  q=[tree.value]
  until q.empty?
    n=q.pop
    q.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && [:markdown_area,:house_toolbar].include?(n.name)
    args=n.arguments.arguments
    if n.name==:markdown_area
      raise unless n.receiver.slice=="form" && args.size==2 && args.first.slice==":body"
      raise unless args.last.elements.map{|a|a.key.slice}==%w[toolbar: required: autofocus: class:]
      raise unless args.last.elements.all?{|a| Prism::StringNode===a.value || Prism::TrueNode===a.value}
    else
      raise unless !n.receiver && args.one? && args.first.elements.one? && Prism::StringNode===args.first.elements.first.value
    end
    sites<<[t["path"],n.location.start_offset,n.name]
  end
end
raise unless sites.map(&:last).sort==[:house_toolbar,:markdown_area]
raise unless File.read(base+"/leaves_helper.rbs").include?("def leafable_edit_form: ((::Page | ::Section | ::Picture)?")
record="(::Page | ::Section | ::Picture)"
rules=[
 ["house_toolbar","**untyped","**::String",%w[toolbar]],
 ["markdown_area","untyped name","::Symbol name",%w[forward]],
 ["markdown_area","**untyped","**(::String | bool)",%w[forward keywords rest]],
 ["markdown_area","?value: untyped","?value: nil",%w[forward keywords default]],
 ["markdown_area","untyped record","#{record} record",%w[forward model expose_record]],
 ["uploads_signed_id_for","untyped record","#{record} record",%w[forward model]],
 ["uploads_signed_id_for","} -> untyped","} -> ::String",%w[signed]],
 ["markdown_area","} -> untyped","} -> ::String",%w[tag]]]
FileUtils.cp_r(base,out)
path=out+"/action_text/tag_helper.rbs"
rbs=File.read(path)
rules.each do |name,from,to,deps|
  next if hold.intersect?(deps)
  raise unless rbs.sub!(/^  def #{name}: .*$/){|s|s.sub(from,to) or raise}
end
RBS::Parser.parse_signature(rbs)
File.write(path,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,sites:,rules:,hold:,verified:false,rename:false,
  requires:["closed reviewed template entries and stable helper dispatch","nil.leaf raises before form builder yield; builder retains model","keyword splat unchanged, value omitted","normal signed global id to_s and HTML tag String"],
  invalidate:"recheck boot, view builder, templates, model union or API changes; HOLD rule dependencies"}))
