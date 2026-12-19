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
sites=Hash.new{|h,k|h[k]=[]}
paths.grep(/\.rb$/).each do |path|
  src=File.read(root+"/"+path)
  next unless src.match?(/sign_in|allows_outside_app\?/)
  tree=Prism.parse(src)
  raise unless tree.success?
  q=[[tree.value,nil]]
  until q.empty?
    n,method=q.pop
    method=n.name if Prism::DefNode===n
    n.compact_child_nodes.each{|c|q<<[c,method]}
    next unless Prism::CallNode===n && [:sign_in,:allows_outside_app?].include?(n.name)
    a=n.arguments.arguments
    raise unless a.one?
    key=if n.name==:allows_outside_app?
      :account
    elsif path.start_with?("test/system/")
      raise unless !n.receiver && Prism::StringNode===a.first
      :system
    else
      raise unless path.start_with?("test/") && !n.receiver
      if Prism::SymbolNode===a.first
        :fixture
      else
        raise unless a.first.slice=="user" && [:approve_code,:approved_code].include?(method)
        :forward
      end
    end
    sites[key]<<[path,n.location.start_offset,method]
  end
end
p sites.transform_values(&:size)
parents=sites[:forward].flat_map do |path,_,method|
  tree=Prism.parse_file(root+"/"+path)
  todo=[tree.value]
  edges=[]
  defaults=[]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    if Prism::DefNode===n && n.name==method
      defaults << n.parameters.optionals.map{|a|a.value.type}
    elsif Prism::CallNode===n && n.name==method
      args=n.arguments&.arguments||[]
      raise unless !n.receiver && (args.empty? || (args.one? && Prism::SymbolNode===args.first))
      edges<<[path,n.location.start_offset,args.empty?]
    end
  end
  raise unless defaults.one? && !edges.empty?
  raise if edges.any?(&:last) && defaults.first!=[:symbol_node]
  edges
end
raise unless parents.size==7
raise unless sites.transform_values(&:size)=={account:5,fixture:121,system:5,forward:3}
raise unless File.read(base+"/oauth/client.rbs").match?(/def verified\?: .* -> bool$/)
rules=[
 ["session_test_helper","sign_in","untyped user","::Symbol user",%w[host fixtures forward]],
 ["account","allows_outside_app?","untyped client","::Oauth::Client? client",%w[client expose]],
 ["account","allows_outside_app?","} -> untyped","} -> bool",%w[client verified]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,from,to,deps|
  next if hold.intersect?(deps)
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  raise unless rbs.sub!(/def #{Regexp.escape(name)}: .*$/){|s|s.sub(from,to) or raise}
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
File.write(out+".json",JSON.pretty_generate({boot:,parents:,sites:,rules:,hold:,verified:false,rename:false,
  requires:["closed reviewed test callers, system subclass mixin precedes inherited helper","three enclosing test methods receive only fixture symbols by same-owner calls or defaults","reviewed controller and model entries supply nullable client, normal verified predicate bool; nil send raises"],
  invalidate:"rebuild on source, fixture, lookup, association or callback changes; HOLD rule inputs"}))
