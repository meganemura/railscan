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
rules={
 "errors"=>["users/profiles_controller","render_errors","untyped errors","::Array[::String] errors",
   [20,23,31],["User errors.full_messages uses string messages","two literal arrays"]],
 "source"=>["page","rendered_html","untyped source","::String source",
   [21,42],["markdown_source returns String","ActiveSupport String#first with positive length returns String"]],
 "move"=>["positionable","before_and_after_for","moving: untyped","moving: ::Array[(self | ::Leaf)]",
   [46],["self preserved as receiver type even for additional hosts","lock preserves self","followed_by is Array[Leaf]","fresh splat before call"]]
}
sites=Hash.new { |h,k| h[k]=[] }
paths.grep(%r{^app/.*\.rb$}).each do |path|
  tree=Prism.parse_file(File.join(root,path))
  raise path unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n
    key=rules.keys.find { |k| rules[k][1]==n.name.to_s }
    next unless key
    next if key=="errors" && path=="app/controllers/books_controller.rb"
    raise if n.receiver
    sites[key] << [path,n.message_loc.start_line]
  end
end
FileUtils.cp_r(base,out)
rules.each do |key,(file,name,from,to,lines,_)|
  raise sites.inspect unless sites[key].map(&:last).sort==lines
  target=out+"/"+file+".rbs"
  src=File.read(target)
  raise if key=="move" && !src.include?("?followed_by: ::Array[::Leaf]")
  raise if key=="source" && !src.match?(/def markdown_source: .* -> ::String$/)
  rows=src.lines.select { |l| l.include?("private def #{name}:") }
  raise unless rows.one? && rows.first.include?(from)
  next if hold.include?(key)
  updated=src.sub(rows.first){ rows.first.sub(from,to) }
  RBS::Parser.parse_signature(updated)
  File.write(target,updated)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,sites:sites,rules:rules,held:hold,
  assumptions:"closed private entries, pinned normal dispatch, no argument mutation",
  withdraw:"recheck affected owner on lookup, entry, library, callback or input change",
  verified:false,rename:false}))
