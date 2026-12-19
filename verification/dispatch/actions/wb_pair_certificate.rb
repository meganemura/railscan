require "json"
require "digest"
require "prism"
root,blank,flow,left,right,out=ARGV
sha=->(p){Digest::SHA256.file(p).hexdigest}
raise unless sha[blank]=="7ce7acb5156647fde7edb5b3b7b3bd35e5f9362a0dfb025fa8b613cabf9bf7d2"
raise unless sha[flow]=="f2e6a1c9353a31db4e7ab9449aec402d6e0ed3191779a0c21407c9455a9a8250"
deps=JSON.parse(File.read(flow)).fetch("source")
deps.each{|path,h|raise path unless sha[File.join(root,path)]==h}
file="app/models/embed_provider.rb"
tree=Prism.parse_file(File.join(root,file))
raise unless tree.success?
expected={
 [148,"[]"]=>"::RBS::Unnamed::ENVClass#[]",
 [148,"presence"]=>"::Object#presence",
 [148,"first"]=>"::Account.first",
 [148,"embed_providers"]=>"::Account#embed_providers",
 [150,"resolve"]=>"::EmbedProvider.resolve",
 [156,"parse_environment"]=>"::EmbedProvider.parse_environment"
}
spans={}
tree.value.breadth_first_search do |n|
  if Prism::CallNode===n
    l=n.location
    key=[l.start_line,n.name.to_s]
    if expected.key?(key)
      raise if spans.key?(key)
      spans[key]=[l.start_line,l.start_column,l.end_line,l.end_column,n.name.to_s]
    end
  end
  false
end
raise unless spans.size==expected.size
[left,right].each do |report|
  files=JSON.parse(File.read(report)).fetch("files").select{|f|f["path"]==file}
  raise unless files.one? && files.first["status"]=="typed"
  groups=files.first.fetch("calls").group_by{|c|[*c["start"].values_at("line","column"),*c["end"].values_at("line","column"),c["method_name"]]}
  expected.each do |key,owner|
    rows=groups.fetch(spans.fetch(key))
    raise key.inspect unless rows.one? && rows.first["kind"]=="typed" && rows.first["method_decls"]==[owner]
  end
end
hold=ENV.fetch("HOLD","").split(",")
raw=%w[env presence order cache unpack binding closed]
rules={raw:raw,second:%w[db order cache unpack binding closed],source:raw+%w[db shape]}
raise unless (hold-rules.values.flatten).empty?
File.write(out,JSON.pretty_generate({source:deps,flow:sha[flow],blank:sha[blank],reports:[sha[left],sha[right]],
  edges:spans.map{|key,span|[span,expected.fetch(key)]},
  rules:rules.transform_values{|ids|{requires:ids,missing:ids & hold,active:(ids & hold).empty?}},
  assumes:"normal arrival, closed ordinary private dispatch, no comparison side effects on the pair, stable bindings; DB needs fresh standard decoding; shape checks arity only",
  verified:false,rename:false}))
