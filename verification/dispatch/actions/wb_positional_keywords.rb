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
paths.grep(%r{^test/system/.*\.rb$}).each do |p|
  t=Prism.parse_file(root+"/"+p)
  raise unless t.success?
  q=[t.value]
  until q.empty?
    n=q.pop
    q.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && [:sign_in,:fill_house_editor].include?(n.name)
    args=n.arguments.arguments
    raise unless !n.receiver && Prism::StringNode===args.first
    if n.name==:sign_in
      raise unless args.one?
    else
      raise unless args.size==2 && Prism::KeywordHashNode===args.last && args.last.elements.one?
      pair=args.last.elements.first
      raise unless pair.key.slice=="with:" && Prism::StringNode===pair.value
    end
    sites<<[p,n.name,n.location.start_offset]
  end
end
raise unless sites.map{|s|s[1]}.tally=={sign_in:5,fill_house_editor:1}
path="/system_test_helper.rbs"
rbs=File.read(base+path)
unless hold.include?("host")
  raise unless rbs.sub!("untyped email_address, ?untyped password","::String email_address, ?::String password")
  raise unless rbs.sub!("untyped name, untyped content","::String name, { with: ::String } content") unless hold.include?("packing")
end
RBS::Parser.parse_signature(rbs)
FileUtils.cp_r(base,out)
File.write(out+path,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,sites:,hold:,verified:false,rename:false,
  requires:["closed system test hierarchy only; stable helper precedence; literal password default","no keyword formal; Ruby packs final keyword list as positional hash"],
  invalidate:"recheck on caller, helper signature or host change; HOLD=packing or host"}))
