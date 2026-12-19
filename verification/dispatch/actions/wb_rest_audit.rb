require "json"
require "set"
require "rbs"
require "digest"
boot,slots,dir,out=ARGV
methods={}
JSON.parse(File.read(boot)).fetch("namespaces").each do |n|
  n.fetch("defined_methods").each do |m|
    key=["::"+n.fetch("name"),m.fetch("singleton").to_s,m.fetch("name")]
    raise key.inspect if methods.key?(key)
    methods[key]=m.fetch("parameters")
  end
end
missing=File.readlines(slots,chomp:true).map{|l|l.split("\t")}.select{|r|r[4]=="untyped"}
wanted=missing.map{|r|r.first(3)}.to_set
index=Hash.new{|h,k|h[k]=[]}
def visit(nodes,prefix,index,wanted,file,includes,interfaces)
  nodes.each do |d|
    interface=RBS::AST::Declarations::Interface===d
    next unless interface || RBS::AST::Declarations::Class===d || RBS::AST::Declarations::Module===d
    owner=d.name.absolute? ? d.name.to_s : "#{prefix}::#{d.name}"
    unless interface
      d.members.grep(RBS::AST::Members::Include).each do |inc|
        includes[owner]<<inc.name.to_s if inc.name.absolute? && inc.args.empty?
      end
    end
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      kinds=m.kind==:singleton_instance ? [true,false] : [m.kind==:singleton]
      kinds.each do |k|
        key=[owner,k.to_s,m.name.to_s]
        if interface
          interfaces[key]<<[file,m,owner]
        elsif wanted.include?(key)
          index[key]<<[file,m,owner]
        end
      end
    end
    visit(d.members,owner,index,wanted,file,includes,interfaces)
  end
end
includes=Hash.new{|h,k|h[k]=[]}
interfaces=Hash.new{|h,k|h[k]=[]}
Dir.chdir(dir) do
  Dir["**/*.rbs"].sort.each{|file|visit(RBS::Parser.parse_signature(File.read(file)).last,"",index,wanted,file,includes,interfaces)}
end
rows=missing.map do |o,s,m,slot,_|
  key=[o,s,m]
  direct=index[key]
  inherited=s=="false" ? includes[o].flat_map{|i|interfaces[[i,s,m]]} : []
  defs=direct.empty? ? inherited : direct
  if slot=="result"
    type=nil
    reason="no_unique_result"
    if defs.one? && defs.first[1].overloads.one?
      type=defs.first[1].overloads.first.method_type.type.return_type.to_s
      reason=case type
      when "untyped","void" then type
      else direct.empty? ? "included_result" : "direct_result"
      end
    end
    next {key:key,slot:slot,kind:"result",reason:reason,type:type,owners:defs.map(&:last),files:defs.map(&:first)}
  end
  name=slot.delete_prefix("param:")
  kinds=methods.fetch(key).select{|_,n|n==name}.map(&:first)
  raise unless kinds.one?
  kind=kinds.first
  reason="named"
  type=nil
  if %w[* **].include?(name)
    raise unless {"*"=>"rest","**"=>"keyrest"}[name]==kind
    reason="ambiguous_or_missing"
    if defs.one? && defs.first[1].overloads.one?
      fn=defs.first[1].overloads.first.method_type.type
      arg=kind=="rest" ? fn.rest_positionals : fn.rest_keywords
      if arg && !arg.name
        type=arg.type.to_s
        reason=type=="untyped" ? "untyped_rest" : "anonymous_typed"
      end
    end
  end
  {key:key,slot:slot,kind:kind,reason:reason,type:type,owners:defs.map(&:last),files:defs.map(&:first)}
end
p rows.map{|r|[r[:reason],r[:kind]]}.tally
p rows.select{|r|r[:reason]=="anonymous_typed"}.map{|r|r[:key]}
File.write(out,JSON.pretty_generate({inputs:[boot,slots].map{|p|Digest::SHA256.file(p).hexdigest},rows:rows,official_delta:0}))
