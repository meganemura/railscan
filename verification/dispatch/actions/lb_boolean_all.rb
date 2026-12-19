require "fileutils"
require_relative "lb_normal_tail"
require_relative "lb_boolean"
root,out=ARGV
raise "use a fresh output" if File.exist?(out) || File.exist?(out+".tree")
report=File.join(root,"base.json")
files=JSON.parse(File.read(report))["files"].select{|f|f["kind"]=="ruby"}
raise unless files.map{|f|f["path"]}.sort==Dir.glob("app/**/*.rb",base:root).sort
hold=ENV["HOLD"].to_s.split(",")
proxy={}
Dir.glob("sig/sigfactory/**/*.rbs",base:root).each do |path|
  src=File.read(File.join(root,path))
  src.scan(/^class (::[\w:]+) < ::ActiveRecord::Associations::CollectionProxy$/).flatten.each do |name|
    raise if proxy.key?(name)
    proxy[name]=[path,Digest::SHA256.hexdigest(src)]
  end
end
rows=[]
sources={}
files.each do |f|
  path=f.fetch("path")
  src=File.join(root,path)
  sources[path]=Digest::SHA256.file(src).hexdigest
  ast=Prism.parse_file(src)
  raise unless ast.success?
  ast.value.breadth_first_search do |node|
    if Prism::DefNode===node
      rows<<{path:,line:node.location.start_line,name:node.name,reason:"context"}
    end
    false
  end
  ast.value.statements.body.each do |cls|
    next unless Prism::ClassNode===cls || Prism::ModuleNode===cls
    next unless Prism::StatementsNode===cls.body
    owner="::"+cls.constant_path.slice.delete_prefix("::")
    cls.body.body.grep(Prism::DefNode).each do |m|
      next if m.receiver
      row=rows.find{|r|r[:path]==path && r[:line]==m.location.start_line && r[:name]==m.name}
      row[:owner]=owner
      row[:reason]="no_unique_signature"
      next unless f["status"]=="typed" && f["unchecked"]==[]
      next unless Prism::StatementsNode===m.body
      row[:proof]=ExitBool.prove(m.body.body.first,f["calls"],hold,proxy) if m.body.body.one?
      row[:proof] ||= NormalTail.prove(m.body,f["calls"],hold,owner)
    end
  end
end
by_key=rows.group_by{|r|[r[:owner],r[:name]]}
sigs=Hash.new{|h,k|h[k]=[]}
Dir.glob("sig/sigfactory/**/*.rbs",base:root).each do |path|
  src=File.read(File.join(root,path))
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[decl.name.to_s,m.name]
      next unless m.kind==:instance && by_key.key?(key)
      sigs[key]<<[path,m,Digest::SHA256.hexdigest(src)]
    end
  end
end
rows.each do |r|
  key=r.values_at(:owner,:name)
  next unless r[:owner] && by_key[key].one? && sigs[key].one?
  path,m,digest=sigs[key].first
  next unless m.overloads.one?
  ret=m.overloads.first.method_type.type.return_type.location
  r[:reason]="already_typed"
  next unless ret.source=="untyped"
  r[:reason]="open_exit"
  next unless r[:proof]
  r.merge!(reason:"conditional",signature:path,digest:,range:[ret.start_pos,ret.end_pos],type:r[:proof].fetch("type","bool"))
end
p [files.size,rows.size,rows.map{|r|r[:reason]}.tally]
p rows.select{|r|r[:type]}.map{|r|r.values_at(:owner,:name)}
File.write(out,JSON.generate({rows:,sources:,checker:Digest::SHA256.file(report).hexdigest,assume:%w[matching_sources stable_dispatch complete_owners standard_contracts no_nonlocal_exit],verified:false,rename:false}))
rows.select{|r|r[:type]}.group_by{|r|r[:signature]}.each do |path,edits|
  src=File.read(File.join(root,path))
  edits.sort_by{|r|r[:range].first}.reverse_each{|r|l,h=r[:range];raise unless src[l...h]=="untyped";src[l...h]=r[:type]}
  RBS::Parser.parse_signature(src)
  dest=File.join(out+".tree",path)
  FileUtils.mkdir_p(File.dirname(dest))
  File.write(dest,src)
end
