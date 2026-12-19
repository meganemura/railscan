require "prism"
require "json"
require "active_support"
require "active_support/core_ext/module/delegation"
require "digest"
dir=ARGV.first
app=File.expand_path("verification/targets/lobsters")
raise unless ActiveSupport::VERSION::STRING=="8.1.4.1"
inventory="#{dir}/lobsters.json"
raise unless Digest::SHA256.file(inventory).hexdigest=="e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"
files=JSON.load_file(inventory).to_h{|path,sha,_|[path,sha]}
bundle="#{dir}/bundle.json"
raise unless Digest::SHA256.file(bundle).hexdigest=="6c91d1e2e8e242c56f8472c218c50d407561a8241bcaa4bee1df79d8d5e04939"
rows=JSON.load_file(bundle).fetch("output")
sites={}
def visit(n,owner,path,sites)
  if Prism::ClassNode===n || Prism::ModuleNode===n
    owner+="::#{n.constant_path.slice}"
  end
  if Prism::CallNode===n && !n.receiver && %i[attr_reader attr_accessor].include?(n.name)
    names=n.arguments.arguments.map(&:unescaped)
  elsif Prism::DefNode===n && !n.receiver
    names=[n.name.to_s]
  else
    names=[]
  end
  names.each do |name|
    raise name if sites.key?([owner,name])
    sites[[owner,name]]=[path,n.location.start_line]
  end
  n.compact_child_nodes.each{|c|visit(c,owner,path,sites)}
end
%w[helpers/interval_helper models/search models/short_id models/comment_vote_hydrator models/flagged_commenters].each do |p|
  path="app/#{p}.rb"
  file="#{app}/#{path}"
  raise path unless files.fetch(path)==Digest::SHA256.file(file).hexdigest
  tree=Prism.parse_file(file)
  raise unless tree.success?
  visit(tree.value,"",path,sites)
  require file
end
out=rows.map do |row|
  owner,name=row.values_at("owner","name")
  site=sites[[owner,name]]
  expected={owner:,name:,arity:name=="invalid" ? 1 : 0}
  next {expected:,actual:nil} unless site
  path,line=site
  klass=Object.const_get(owner)
  m=klass.public_instance_method(name)
  actual_file,actual_line=m.source_location
  raise name unless m.owner.equal?(klass) && m.original_name.to_s==name && actual_file=="#{app}/#{path}" &&
    m==klass.public_instance_method(name)
  {expected:expected.merge(path:,line:,sha:files.fetch(path)),
   actual:{owner:"::#{m.owner.name}",name:m.original_name.to_s,arity:m.arity,
           path:actual_file.delete_prefix("#{app}/"),line:actual_line,sha:Digest::SHA256.file(actual_file).hexdigest}}
end
p out.select{|x|x[:actual]}.map{|x|x[:actual][:owner]}.tally
File.write("#{dir}/owners.json",JSON.pretty_generate(out))
