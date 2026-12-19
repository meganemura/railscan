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
gems=ENV.fetch("GEM_SOURCES")
deps=["rails-html-sanitizer-*/lib/rails/html/scrubbers.rb","nokogiri-*/lib/nokogiri/xml/node.rb"].to_h do |glob|
  files=Dir.glob(File.join(gems,glob))
  raise unless files.one?
  [glob,Digest::SHA256.file(files.first).hexdigest]
end
edges=[]
paths.grep(%r{^app/.*\.rb$}).each do |path|
  tree=Prism.parse_file(File.join(root,path))
  raise path unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && %i[allows? match parse].include?(n.name)
    next unless n.receiver&.slice=="EmbedProvider" || (!n.receiver && path=="app/models/embed_provider.rb")
    arg=n.arguments.arguments.fetch(0)
    edges << [path,n.message_loc.start_line,n.name,arg.name]
  end
end
raise edges.inspect unless edges.sort==[
 ["app/models/embed_provider.rb",91,:parse,:src],["app/models/embed_provider.rb",98,:match,:src],
 ["app/models/html_scrubber.rb",50,:allows?,:[]],["app/models/html_scrubber.rb",63,:match,:[]]]
rules=[
 ["html_scrubber","scrub_attribute?","name","::String",%w[name]],
 ["embed_provider","self.allows?","src","::String?",%w[value]],
 ["embed_provider","self.match","src","::String?",%w[value]],
 ["embed_provider","self.parse","src","::String",%w[value guard]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,param,type,keys|
  next if hold.intersect?(keys)
  path=out+"/"+file+".rbs"
  src=File.read(path)
  before="def #{name}: (untyped #{param})"
  raise unless src.lines.count { _1.include?(before) }==1
  updated=src.sub(before,"def #{name}: (#{type} #{param})")
  RBS::Parser.parse_signature(updated)
  File.write(path,updated)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,deps:deps,edges:edges,rules:rules,held:hold,
  assumptions:{name:"PermitScrubber callback with native attribute name String",
    value:"closed app calls, native element attribute read String or nil, standard forwarding",
    guard:"nil.blank? truthy, no rebinding before parse"},
  unknown:"native node type not in saved declarations, external direct calls not covered",
  invalidate:"recheck affected keys on native contract, gem digest, lookup, callback, entry or branch change",
  verified:false,rename:false}))
