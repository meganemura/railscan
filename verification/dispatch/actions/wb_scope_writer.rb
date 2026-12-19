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
pins=ARGV.drop(4).take(4).map{|path| Digest::SHA256.file(path).hexdigest}
raise unless pins==%w[dc4e0676461d0df8567416634f6fa82b9a2d38c8d7a927154e1a8882e3a45cd8 ecac12083bc8c61ac3e66898a99f5f2c30c3cb3b06afd438a7611f7fea23b00b f619ec0ef6a8299994709ea95a3e9c1f3afd977a15d23b7aa71ee3ddff522ba4 4966d4dd0032e6b10a235fa9628080139801787757db6d70539ba64dd70ed0f5]
raise unless File.read(root+"/Gemfile.lock").include?("439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7")
unless hold.intersect?(%w[closed permit imports])
  src=ARGV.fetch(8)
  raise unless File.read(root+"/Gemfile.lock").include?("rack-test (2.2.0)")
  raise unless Digest::SHA256.file(src).hexdigest=="15b953ae6068e88efdfb313548e9cc4e0b014dab8983b7e8315ad95e67c24f10"
  tree=Prism.parse_file(src)
  raise unless tree.success?
  body=tree.value.statements
  path=[]
  declarations=[Prism::ModuleNode,Prism::ModuleNode,Prism::ClassNode].map do |kind|
    children=body.body.grep(kind)
    raise unless children.one?
    node=children.first
    raise if kind==Prism::ClassNode && node.superclass
    path<<node.constant_path.slice
    body=node.body
    "#{kind==Prism::ClassNode ? 'class' : 'module'} ::#{path.join('::')}\nend\n"
  end
  raise unless path==%w[Rack Test UploadedFile]
  support=declarations.drop(1).join
  RBS::Parser.parse_signature(support)
end
FileUtils.cp_r(base,out)
File.write(out+"/rack_test_support.rbs",support) if support
scalar="(::String | ::Symbol | nil | ::Numeric | bool | ::Date | ::Time | ::StringIO | ::IO | ::ActionDispatch::Http::UploadedFile | ::Rack::Test::UploadedFile)"
rules=[
 ["action_text/has_markdown/class_methods","has_markdown","} -> untyped","} -> ::Symbol?",%w[scope delegation batch]],
 ["action_text/has_markdown/class_methods","has_markdown","strict_loading: untyped","strict_loading: bool",%w[default closed]],
 ["page","body=","untyped content","#{scalar} content",%w[closed permit imports]],
 ["page","body=","} -> untyped","} -> #{scalar}",%w[closed permit imports rhs]]]
rules.each do |file,name,from,to,deps|
  next if hold.intersect?(deps)
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  raise unless rbs.sub!(/^  def #{name}: .*$/){|s|s.sub(from,to) or raise}
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
File.write(out+".json",JSON.pretty_generate({boot:,pins:,rules:,hold:,verified:false,rename:false,
  requires:["pinned Rails scope tail delegate returns cached symbol or nil if defined","sole macro call omits keyword, standard boolean default","closed writer via scalar permit or text imports/tests only; no subsequent mutation or multiparameter construction","normal assignment yields input before storage conversion"],
  invalidate:"recheck Rails lock, writer inputs and boot, HOLD dependency names"}))
