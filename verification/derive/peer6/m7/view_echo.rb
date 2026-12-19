require_relative "mint_replay"
require "fileutils"
require "open3"
root,old,src,out=ARGV
views=JSON.parse(pin(src,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
pin("#{root}/certificate.json","f068895f4fa59bee3e9e302a9da574d5e32bbaf87ac3879e32152f033e2f39e5")
def load_tree(root)
  paths=Dir.glob("#{root}/sig/**/*.rbs").sort
  raise unless paths.size==835
  paths.to_h do |p|
    text=File.read(p)
    [p.delete_prefix("#{root}/sig/"),[text,RBS::Parser.parse_signature(text).last]]
  end
end
def methods_of(d)
  d.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:instance}
end
def direct(tree)
  rules={"ActionText::TagHelper"=>%i[house_toolbar house_toolbar_button house_toolbar_file_upload_button markdown_area uploads_signed_id_for],"LeavesHelper"=>[:leafable_edit_form]}
  table={}
  tree.each_value do |_,decls|
    decls.grep(RBS::AST::Declarations::Module).each do |d|
      owner=d.name.to_s.delete_prefix("::")
      methods_of(d).each do |m|
        next unless rules.fetch(owner,[]).include?(m.name)
        raise if table.key?(m.name) || m.visibility || m.overloading? || !m.overloads.one?
        table[m.name]=[owner,m.overloads.first.method_type]
      end
    end
  end
  raise unless table.size==6
  table
end
tree=load_tree(root)
prev=direct(load_tree(old))
current=direct(tree)
Dir.mkdir(out)
audit=[]
tree.each do |path,(text,decls)|
  edits=[]
  decls.grep(RBS::AST::Declarations::Interface).each do |d|
    next unless d.name.to_s.end_with?("::_View")
    owner=d.name.to_s.delete_prefix("::").delete_suffix("::_View")
    parents=views.select{|v|v.fetch("helpers").include?(owner)}
    methods_of(d).each do |m|
      next unless current.key?(m.name)
      provider,mt=current.fetch(m.name)
      raise unless m.overloads.one? && !m.overloading? && !m.visibility
      original=m.overloads.first.method_type
      raise unless [provider,original]==prev.fetch(m.name)
      ok=!parents.empty? && parents.all?{|v|v["helpers"].include?(provider)}
      audit << [path,d.name.to_s,m.name,provider,parents.map{|v|v["owner"]},ok,mt.to_s,original.to_s]
      next unless ok
      edits << [original.location.start_pos,original.location.end_pos,mt.to_s]
    end
  end
  edits.sort.reverse_each{|lo,hi,value|text[lo...hi]=value}
  dest="#{out}/sig/#{path}"
  FileUtils.mkdir_p(File.dirname(dest))
  File.write(dest,text)
end
FileUtils.cp("#{root}/certificate.json",out)
File.write("#{out}/audit.json",JSON.generate(audit))
p audit.group_by{|r|r[5]}.transform_values(&:size)
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
names=env.interface_decls.keys.to_h{|k|[k.to_s,k]}
proof=audit.map do |path,iface,name,provider,parents,ok,mt,original|
  m=builder.build_interface(names.fetch(iface)).methods.fetch(name)
  key=JSON.generate([path,iface,name,provider,parents])
  raise unless m.defined_in.to_s==iface && m.defs.all?{|td|td.member.location.buffer.name.to_s.end_with?("/"+path)}
  [{key:key,visibility:"public",branches:[ok ? mt : original]},
   {key:key,visibility:m.accessibility,branches:m.method_types.map(&:to_s)}]
end
raise unless proof.size==89 && proof.map{|x|x.first[:key]}.uniq.size==89
[proof,proof.drop(1)].each_with_index do |rows,j|
  cert="#{out}/interfaces#{j}.json"
  File.write(cert,JSON.generate([proof.map(&:first),rows.map(&:last)]))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Whole.lean"),cert)
  raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==j.zero?
end
