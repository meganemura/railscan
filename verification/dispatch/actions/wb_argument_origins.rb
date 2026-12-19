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
sites=[]
constants={}
paths.grep(/\.rb$/).each do |p|
  next unless File.read(root+"/"+p).match?(/bearer_headers|api_headers|ACCESS_TOKEN|API_TOKEN/)
  tree=Prism.parse_file(root+"/"+p)
  raise p unless tree.success?
  queue=[tree.value]
  until queue.empty?
    n=queue.pop
    queue.concat(n.compact_child_nodes)
    if Prism::ConstantWriteNode===n && n.name.to_s.match?(/(?:ACCESS|API)_TOKEN$/)
      raise if constants.key?(n.name)
      constants[n.name]=n.value.type
    end
    next unless Prism::CallNode===n && [:bearer_headers,:api_headers].include?(n.name)
    args=n.arguments&.arguments||[]
    raise unless n.receiver.nil? && args.size<=1 && p.start_with?("test/")
    a=args.first
    kind=case a
    when nil then :default
    when Prism::ConstantReadNode then :constant
    when Prism::StringNode, Prism::InterpolatedStringNode then :string
    when Prism::InstanceVariableReadNode then :ivar
    when Prism::LocalVariableReadNode then a.name
    when Prism::CallNode then a.name
    else raise a.type.to_s
    end
    raise if kind==:[] && a.arguments.arguments.first.unescaped!="access_token"
    raise if kind==:ivar && a.name!=:@access_token
    sites<<[p,n.location.start_line,n.name,kind]
  end
end
p constants.values.tally
p sites.map{|s|s.last(2)}.tally
raise unless constants.values.tally=={interpolated_string_node:8}
raise unless sites.map { |s| s[2] }.tally=={bearer_headers:127,api_headers:4}
deps=%w[oauth/access_token api_token].to_h do |file|
  f=base+"/"+file+".rbs"
  raise unless File.read(f).include?("def raw_token: () ?{ (?) -> untyped } -> ::String?")
  [file,Digest::SHA256.file(f).hexdigest]
end
file="/oauth_test_helper.rbs"
src=File.read(base+file)
if hold.empty?
  raise unless src.sub!("def bearer_headers: (?untyped token)", "def bearer_headers: (?::String? token)")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+file,src)
File.write(out+".json",JSON.pretty_generate(boot:boot,deps:deps,sites:sites,hold:hold,
  requires:["closed test calls, pinned constant resolution and ordinary string interpolation",
    "iteration over reviewed literal lists and unchanged forwarded defaults, no shadow writes",
    "issued raw reader String or nil, response field missing or String, no replacement fixtures"],
  verified:false,rename:false))
