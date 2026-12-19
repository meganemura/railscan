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
gems={"rails-439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activesupport/lib/active_support/testing/assertions.rb"=>"cdec198c75f21e808a0c05d04cd75cdf785cf001586eb8d37d0d6b34c0b99d7e",
 "minitest-6.0.6/lib/minitest/assertions.rb"=>"37e72395887148fdfb30f559673c2d7b975402c2c66e6166a3bfb03e367bc726"}
gems.each do |file,sha|
  next if hold.include?("all")
  hold << (file.start_with?("mini") ? "assert" : "negative") unless Digest::SHA256.file(file.start_with?("rails-") ? ENV.fetch("ASSERTIONS","") : File.join(ENV.fetch("GEMS"),file)).hexdigest==sha
rescue Errno::ENOENT
  hold << (file.start_with?("mini") ? "assert" : "negative")
end
edges=[]
paths.grep(%r{^test/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:configure_mcp_server
      edges<<[file,n.location.start_line,n.arguments&.arguments&.map(&:type)]
    end
    false
  end
end
p edges.map(&:last).tally
rules=[
 ["session","sign_in","} -> untyped","} -> true",%w[assert]],
 ["session","sign_out","} -> untyped","} -> true",%w[assert negative]],
 ["oauth","bearer_headers","} -> untyped","} -> ::Hash[::String, ::String]",%w[literal]],
 ["oauth","configure_mcp_server","?untyped url","?::String? url",%w[config url]],
 ["oauth","configure_mcp_server","?untyped secret","?::String? secret",%w[config second]],
 ["oauth","configure_mcp_server","} -> untyped","} -> ::String?",%w[config second assignment]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,old,new_type,deps|
  next if hold.intersect?(deps+["all"])
  target=out+"/"+file+"_test_helper.rbs"
  src=File.read(target)
  rows=src.lines.select{|line|line.include?("def #{name}:") && line.include?(old)}
  raise name unless rows.one?
  src.sub!(rows.first){rows.first.sub(old,new_type)}
  RBS::Parser.parse_signature(src)
  File.write(target,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,gems:gems,held:hold,rules:rules,edges:edges,
 conditions:{assert:"standard test host, assertion raises or returns true",negative:"negative assertion ends in assertion",
 literal:"string literal key and interpolation on normal exit",config:"fixed test callers, initial ENV presence, no external writes, unchanged setup snapshot restored via splat",
 url:"literal string collections, nil or default",second:"string constant, literal, nil or default",
 assignment:"setter expression evaluates to RHS on normal exit"},
 verified:false,rename:false}))
