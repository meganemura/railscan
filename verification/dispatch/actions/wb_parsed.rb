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
peer=File.read(ENV.fetch("PEER"))
sha=Digest::SHA256.hexdigest(peer)
raise unless sha=="c50184902c1e27f22a7185f460505c0ed70dac86d62319b00b8ca8363e77a04e"
gem_sha=Digest::SHA256.file(ENV.fetch("PARSER_GEM")).hexdigest
raise unless gem_sha=="bae298bda01db95788a4d6452f1670a3d198c6716c8d3727db9a95533deb7b7b"
api=peer.lines[12,4].map { |line| line.delete_prefix("+    ") }.join
if hold.include?("content")
  raise unless api.sub!("def content: () -> ::String","def content: () -> untyped")
end
RBS::Parser.parse_signature(api)
sites={}
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  ast=Prism.parse_file(File.join(root,file))
  raise unless ast.success?
  ast.value.breadth_first_search do |n|
    if Prism::CallNode===n && %i[load_markdown_page load_section].include?(n.name)
      raise if sites.key?(n.name) || n.receiver || file!="app/models/demo_content.rb"
      arg=n.arguments.arguments.fetch(1)
      raise unless Prism::LocalVariableReadNode===arg && arg.name==:front_matter
      sites[n.name]=n.message_loc.start_line
    end
    false
  end
end
raise unless sites=={load_section:23,load_markdown_page:25}
FileUtils.cp_r(base,out)
path=out+"/demo_content.rbs"
src=File.read(path)
active=sites.keys.reject { |name| hold.intersect?(["parser",name.to_s]) }
active.each do |name|
  old="private def self.#{name}: (::Book book, untyped front_matter)"
  raise unless src.sub!(old,old.sub("untyped","::FrontMatterParser::Parsed"))
end
unless active.empty?
  src+="\n"+api
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,gem_sha:gem_sha,peer:sha,sites:sites,active:active,held:hold,
  assumes:["peer b133a079 alignment and reviewed direct entries","default markdown syntax and ordinary File.open",
    "line 20 normal result unchanged through predicate","closed Parsed construction, content is String"],
  unknown:"metadata values, alternate syntax and external construction",verified:false,rename:false,
  invalidate:"withdraw both on producer, guard write, parser or lookup change; single edge on extra caller"}))
