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
pins={"callbacks"=>"8f69f2526606cd977482a1e14956066d9c18ae535231f090c627557448b65505",
 "setup_and_teardown"=>"8a5b358f49f2aa0ba5fd47ac5aab73f207761f70af9c42ee6605eadb031589f9"}
pins.each do |key,sha|
  file=File.join(ENV.fetch("SRC","tmp"),key+"1546.rb")
  hold<<key unless File.file?(file) && Digest::SHA256.file(file).hexdigest==sha
end
names={"OauthTestHelper"=>"oauth_test_helper","ClientMetadataDocumentTestHelper"=>"client_metadata_document_test_helper"}
sites=[]
paths.grep(%r{^test/.*\.rb$}).each do |path|
  tree=Prism.parse_file(File.join(root,path))
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:include && n.arguments
      n.arguments.arguments.each do |arg|
        sites<<[path,n.location.start_line,arg.slice] if names.key?(arg.slice)
      end
    end
    false
  end
end
raise unless sites.sort==names.keys.sort.map{|name|["test/test_helper.rb",14,name]}
rules=[["untyped base","singleton(::ActiveSupport::TestCase) base",%w[host]],
 ["} -> untyped","} -> ::Array[::Class]",%w[host setup_and_teardown callbacks descendants iteration]]]
FileUtils.cp_r(base,out)
names.each do |name,stem|
  tree=Prism.parse_file(root+"/test/test_helpers/"+stem+".rb")
  method=tree.value.breadth_first_search{|n|Prism::DefNode===n && n.name==:included}
  tail=method.body.body.last
  raise unless tail.name==:teardown && tail.receiver.name==:base && tail.block
  file=out+"/"+stem+".rbs"
  src=File.read(file)
  rules.each do |old,new_type,deps|
    next if name=="OauthTestHelper" && old=="untyped base" && hold.include?("splat")
    next if hold.intersect?(deps+["all",name])
    row=src.lines.find{|l|l.include?("def self.included:") && l.include?(old)} or raise
    src.sub!(row,row.sub(old,new_type))
  end
  RBS::Parser.parse_signature(src)
  File.write(file,src)
end
if ENV["TEST_PHASE"]=="1" && hold.intersection(%w[all host]).empty?
  file=out+"/active_support/test_case.rbs"
  src=File.read(file)
  mods=sites.map(&:last).reject{|m|hold.include?(m)}
  mods.delete("OauthTestHelper") if hold.include?("splat")
  if ENV["SNAPSHOT"]=="1" && mods.include?("OauthTestHelper")
    src.sub!(/^class ::ActiveSupport::TestCase .*$/){|row|row+"\n  @mcp_server_config_before: [::String?, ::String?]"} or raise
  end
  # Ruby include A, B installs B first, then A.
  src.sub!(/^class ::ActiveSupport::TestCase .*$/){|line|line+mods.reverse.map{|m|"\n  include ::#{m}"}.join} or raise
  RBS::Parser.parse_signature(src)
  File.write(file,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,snapshot:ENV["SNAPSHOT"],test_phase:ENV["TEST_PHASE"],pins:pins,sites:sites,rules:rules,held:hold,
 path:%w[included teardown set_callback __update_callbacks reverse_each],
 requires:{host:"only pinned test class inclusion, no other direct calls or callback overrides",
 descendants:"ordinary array of descendant classes plus self",iteration:"standard reverse_each, no nonlocal block exit or mutation"},
 verified:false,rename:false}))
