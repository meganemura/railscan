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
plan={
  render_rejection:["sessions_controller",2,{"untyped status"=>"::Symbol status"}],
  uploaded_files_only:["uploaded_files",2,{"*untyped names"=>"*::Symbol names"}],
  positioned_within:["positionable/class_methods",1,{"untyped parent"=>"::Symbol parent","association: untyped"=>"association: ::Symbol","filter: untyped"=>"filter: ::Symbol"}]
}
sites=Hash.new{|h,k|h[k]=[]}
paths.each do |p|
  src=File.read(root+"/"+p)
  next unless plan.keys.any?{|k|src.include?(k.to_s)}
  raise unless p.end_with?(".rb")
  t=Prism.parse(src)
  raise unless t.success?
  q=[t.value]
  until q.empty?
    n=q.pop
    q.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && plan.key?(n.name)
    raise if n.receiver
    args=n.arguments.arguments
    case n.name
    when :positioned_within
      raise unless args.size==2 && Prism::SymbolNode===args.first &&
        args.last.elements.map{|e| raise unless Prism::SymbolNode===e.value; e.key.unescaped}.sort==%w[association filter]
    when :uploaded_files_only
      raise unless args.size==2 && Prism::SymbolNode===args.last
    else
      raise unless args.one? && Prism::SymbolNode===args.first
    end
    sites[n.name] << [p,n.location.start_offset]
  end
end
trace=[]
ids={}
add=lambda do |key,needs|
  raise if ids.key?(key)
  head=Digest::SHA256.hexdigest(JSON.generate([boot,key,needs]))
  trace << {head:,needs:}
  ids[key]=head
end
FileUtils.cp_r(base,out)
plan.each do |name,(file,count,changes)|
  raise unless sites[name].size==count
  next if hold.include?(name.to_s)
  deps=sites[name].sort.map{|site| add.call([name,*site],[])}
  deps << add.call([name,"closed stable dispatch"],[])
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  changes.each do |from,to|
    add.call([name,to],deps)
    raise unless rbs.sub!(/def #{name}: .*$/){|line| line.sub(from,to) or raise}
  end
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
File.write(out+".trace",JSON.generate(trace))
File.write(out+".json",JSON.pretty_generate({boot:,sites:,hold:,ids:ids.to_a,verified:false,rename:false,
  requires:["closed reviewed calls only","rate limit instance execution and direct action dispatch","stable concern includes and class DSL owner","no dynamic callers"],
  invalidate:"regenerate on source or boot change, HOLD method name on lost support"}))
