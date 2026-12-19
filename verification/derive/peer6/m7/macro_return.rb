require_relative "forward_catalog"
require "active_support/inflector"
app,base,out,lib=ARGV
pin("#{lib}/enum.rb","d7752d205d3d58cecb99ec8f9126661a3cf9228791aa071a2bf5af5b7f5bc74c")
pin("#{lib}/delegated_type.rb","3796e35b50925420ca69d53ceaf497535902d4b1b968b95d29ac3de448267c89")
pin("#{base}/ledger.json","cd9cb10e996c66b85dc652e39892f891d692d1b6244c16464a1fe61dcc6a9c1a")
idx=catalog(base)
sites={}
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  raw=File.read("#{app}/#{path}")
  sha=Digest::SHA256.hexdigest(raw)
  tree=Prism.parse(raw)
  raise path unless tree.success?
  tree.value.statements.body.each do |decl|
    next unless Prism::ClassNode===decl || Prism::ModuleNode===decl
    owner="::"+decl.constant_path.slice
    nodes=decl.body.is_a?(Prism::StatementsNode) ? decl.body.body : []
    if owner=="::User::Role"
      owner="::User"
      nodes=nodes.select{|n|Prism::CallNode===n && n.name==:included}.flat_map{|n|n.block.body.body}
    end
    nodes.each do |n|
      next unless Prism::CallNode===n && !n.receiver && %i[enum delegated_type].include?(n.name)
      arg=n.arguments.arguments.first
      raise unless Prism::SymbolNode===arg
      enum=n.name==:enum
      method=enum ? ActiveSupport::Inflector.pluralize(arg.unescaped) : "#{arg.unescaped}_types"
      key=owner+"."+method
      raise if sites.key?(key)
      ty=enum ? "::ActiveSupport::HashWithIndifferentAccess" : "::Array[::String]"
      sites[key]=[n.name,ty,path,sha,n.location.start_line]
    end
  end
  [path,sha]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
raise unless sites.size==8
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
%w[certificate.json decoded.json].each{|f|FileUtils.cp("#{base}/#{f}",out)}
edits=Hash.new{|h,k|h[k]=[]}
links={}
idx.each do |key,(path,m,l)|
  target=l||key
  next unless sites.key?(target)
  raise unless m.overloads.one?
  f=m.overloads.first.method_type.type
  raise unless slots(m)=={"return"=>false} && f.return_type.to_s=="untyped"
  loc=f.return_type.location
  edits[path]<<[loc.start_pos,loc.end_pos,sites.fetch(target)[1]]
  links[key]=target
end
raise unless links.values.tally==sites.transform_values{3}
edits.each do |path,list|
  raw=File.read(path)
  list.sort.reverse_each{|lo,hi,s|raw[lo...hi]=s}
  File.write(path.sub(base,out),raw)
end
after=catalog(out)
b,names=builder(out)
good=links.map do |key,target|
  owner,method=key.split(/[.#]/)
  name=names.fetch(owner)
  instance=key.include?("#")
  m=(instance ? b.build_instance(name) : b.build_singleton(name)).methods.fetch(method.to_sym)
  raise key unless bound(m,owner) && m.method_types.map(&:to_s)==branches(after.fetch(key)[1]) && m.method_types.one?
  resolved=after.fetch(key)[2]||key
  kind,ty=sites.fetch(target)
  deps=[sites.keys.index(target)+1]
  {kind:kind,proof:{target:target,resolved:resolved,expected:ty,decoded:m.method_types.first.type.return_type.to_s,needs:deps,active:deps}}
end
bad=good.flat_map{|r|[{active:[]},{resolved:"other"},{decoded:"untyped"}].map{|v|r.merge(proof:r[:proof].merge(v))}+[r.merge(kind:"unknown")]}
file="#{out}/cases.json"
File.write(file,JSON.generate(good+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"MacroReturn.lean"),file)
raise log[0,250] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*24+[false]*96
File.write("#{out}/ledger.json",JSON.pretty_generate({sites:sites,links:links,rules:{},requires:[
  "ordinary inflection, Role included in User, exact macro activation and model dispatch under current scope",
  "enum mapping identity, standard type name conversion, no body replacement; prior scoped forwarding assumptions"]}))
p [sites.size,links.size,bad.size,after.values.select{|_,_,l|l}.sum{|_,m,_|slots(m).values.count(true)}]
