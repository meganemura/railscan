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
hold |= ["stable"] unless ENV["EXPERIMENT_STABLE"]=="1"
rules={
 "format_code"=>["untyped code","::String code",%w[reader stable]],
 "find_by_raw_device_code"=>["untyped raw_device_code","::request_value raw_device_code",%w[request tests]],
 "find_pending_by_user_code"=>["untyped user_code","::request_value user_code",%w[request]],
 "judge_poll!"=>["?approval_code: untyped","?approval_code: ::request_value",%w[request concern]],
 "judge_approval_code!"=>["untyped approval_code","::request_value approval_code",%w[request concern]],
 "approval_code_matches?"=>["untyped code","::request_value code",%w[request concern]],
 "normalize_code"=>["untyped code","::request_value code",%w[request concern guard]]}
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && rules.key?(n.name.to_s)
      edges<<[file,n.location.start_line,n.name,n.receiver&.type,n.arguments.arguments.first.type]
    end
    false
  end
end
p edges.map{|e|e[2]}.tally
raise unless edges.map{|e|e[2].to_s}.uniq.sort==rules.keys.sort
FileUtils.cp_r(base,out)
edited=[]
rules.each do |name,(from,to,deps)|
  next if hold.intersect?(deps+%w[all dispatch])
  target=out+"/oauth/device_grant"+(name.start_with?("judge") ? "/redemption" : "")+".rbs"
  src=File.read(target)
  key=name.start_with?("judge","approval") ? "def " : "def self."
  row=key+name+": ("+from+")"
  raise name unless src.scan(row).one?
  src.sub!(row,row.sub(from,to))
  RBS::Parser.parse_signature(src)
  File.write(target,src)
  edited<<name
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,rules:rules,held:hold,edited:edited,
 requires:{dispatch:"closed routes and stable class dispatch; no additional proxy callers",
 reader:"loaded non-null String plus String? writer contract",stable:"same value on repeated guarded read",
 request:"ordinary params including nil",tests:"standard decoded scalar fields",concern:"grant includes redemption and unchanged forwarding",
 guard:"String branch joins a separate unfiltered request route"},
 verified:false,rename:false}))
