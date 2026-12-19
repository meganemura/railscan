require_relative "forward_catalog"
dir,input,out=ARGV
rows=JSON.parse(pin(input,"5a1f2b7a6d69e1a28ab1ead300d6e9bf2eb510f8ccd70c57c55a5f25f582e078"))
manifest=Dir.chdir(dir){(Dir["*.rb"].sort+Dir["blob/*.rb"].sort).map{|p|"#{Digest::SHA256.file(p).hexdigest}  #{p}\n"}.join}
raise unless Digest::SHA256.hexdigest(manifest)=="cc38cf285bfe36a109f78d4ff5acb221d0d1a253166c784329d448504d23a254"
index={}
manifest.lines.each do |line|
  sha,file=line.split
  parsed=Prism.parse(pin("#{dir}/#{file}",sha))
  decls=parsed.value.statements.body.reject{|n|Prism::CallNode===n}
  raise unless parsed.success? && decls.one?
  decl=decls.first
  owner=decl.constant_path.slice
  raise if index.key?(owner)
  imports=[]
  decl.body.body.grep(Prism::CallNode).each do |c|
    next unless c.name==:include
    imports << "#{owner}::#{c.arguments.arguments.fetch(0).slice}"
  end
  parent=decl.superclass.slice if Prism::ClassNode===decl
  nodes=[decl]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
  methods=nodes.grep(Prism::DefNode).reject(&:receiver).map{|n|n.name.to_s}
  index[owner]={file:,sha:,imports:imports.reverse,parent:,methods:}
end
def chain(index,k)
  return [] if !k || k=="ActiveRecord::Base"
  r=index.fetch(k)
  [k]+r[:imports].flat_map{|i|chain(index,i)}+chain(index,r[:parent])
end
candidates=rows.filter_map do |r|
  next unless r["evidence"].one? && r["evidence"].first.fetch("path").empty?
  path=chain(index,r["evidence"].first.fetch("host"))
  raise unless path.last=="ActiveStorage::Record"
  raise unless (path.flat_map{|k|index.fetch(k)[:methods]} & r["calls"]).empty?
  [r["key"],path]
end
raise unless candidates.size==15
File.write(out,JSON.generate({index:,candidates:,activated:[]}))
p candidates.map{|_,p|p.length}.tally
