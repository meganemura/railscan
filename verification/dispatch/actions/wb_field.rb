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
field=:@access_token_by_header
writes=[]
guards=[]
paths.grep(/\.rb$/).each do |path|
  tree=Prism.parse_file(File.join(root,path))
  raise path unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    if n.is_a?(Prism::DefinedNode) && n.value.is_a?(Prism::InstanceVariableReadNode) && n.value.name==field
      guards << [path,n.location.start_line]
    end
    next unless n.type.to_s.start_with?("instance_variable_") && n.name==field
    next if n.is_a?(Prism::InstanceVariableReadNode)
    raise unless n.is_a?(Prism::InstanceVariableWriteNode) && n.value.name==:find_active_by_raw_token
    writes << [path,n.location.start_line]
  end
end
raise unless guards.size==1 && writes==[[guards.first.first,guards.first.last+1]]
deps=File.readlines(base+"/oauth/access_token.rbs").grep(/forwards_to: ::Oauth::AccessToken.find_active_by_raw_token}/)
raise unless deps.size==2 && deps.all? { _1.strip.end_with?("(::Oauth::AccessToken | nil)") }
FileUtils.cp_r(base,out)
target=out+"/authentication/token_lookup.rbs"
src=File.read(target)
rows=src.lines.grep(/def find_access_token_by_header: .* -> untyped$/)
raise unless rows.one?
unless hold.include?("defined")
  src=src.sub(rows.first){rows.first.sub(/untyped$/,"::Oauth::AccessToken?")}
  RBS::Parser.parse_signature(src)
  File.write(target,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,guards:guards,writes:writes,deps:deps,
  assumes:["fresh controller", "no reflective or external writes", "ordinary relation delegation"],
  paths:["absent: normal store or propagate exception","present: read stored value including nil"],
  withdraw:["lookup change","new write","changed defined guard or return slot","reload"],
  unknown:hold,verified:false,rename:false}))
