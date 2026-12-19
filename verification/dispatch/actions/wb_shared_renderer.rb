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
rails=Digest::SHA256.file(ARGV.fetch(4)).hexdigest
raise unless rails=="13a17a538f63cfcdad70377fa448a7a86ef5e97b81e325ca1644c6be69710894"
parent=JSON.parse(File.read(base+".json"))
raise unless parent["boot"]==boot && !parent["hold"].include?("factory")
raise unless File.read(base+"/markdown_renderer.rbs").match?(/def self.build: .* -> ::Redcarpet::Markdown$/)
writes=[]
paths.grep(/\.rb$/).each do |path|
  tree=Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  todo=[tree.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && n.name==:renderer=
    raise unless n.receiver.slice=="ActionText::Markdown" && Prism::LambdaNode===n.arguments.arguments.first
    writes<<[path,n.location.start_offset]
  end
end
raise unless writes.one?
path="/action_text/markdown.rbs"
rbs=File.read(base+path)
factory="^() -> ::Redcarpet::Markdown"
both="(::Redcarpet::Markdown | (#{factory}))"
deps={"self.renderer="=>%w[factory hook writer],"renderer"=>%w[factory hook writer default shared],
      "self.renderer"=>%w[factory hook writer default shared],"to_html"=>%w[factory hook writer default shared render safe]}
deps.each do |name,needs|
  next if hold.intersect?(needs)
  type=case name
  when "self.renderer=" then factory
  when "to_html" then "::String"
  else both
  end
  raise unless rbs.sub!(/^  def #{Regexp.escape(name)}: .*$/){|line|
    line.sub("(untyped val)","(#{factory} val)").sub("} -> untyped","} -> #{type}")}
end
RBS::Parser.parse_signature(rbs)
FileUtils.cp_r(base,out)
File.write(out+path,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,rails:,writes:,hold:,deps:,verified:false,rename:false,
  parent:Digest::SHA256.file(base+".json").hexdigest,
  requires:["only direct class writer from reviewed hook, no external instance writes or reload","default is direct class_variable_set; reads after initialization may precede hook","try call factory or fallback object, normal render String or nil, postprocess absent or preserves String","nil has no html_safe, String html_safe returns String subtype"],
  unknown:"no reviewed instance writer entry",invalidate:"recompute on hook, native, Rails, receiver, boot or tree change"}))
