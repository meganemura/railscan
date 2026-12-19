require "rbs"
require "prism"
require "digest"
require "json"
require "fileutils"
require "open3"
app,base,out=ARGV
names={string_node:"::String",integer_node:"::Integer",symbol_node:"::Symbol",true_node:"bool",false_node:"bool",nil_node:"nil"}
classes=ARGV[3]=="classes"
require_relative "class_list" if classes
table=ARGV[3]=="table"
require_relative "table_literal" if table
sequence=ARGV[3]=="sequence"
require_relative "string_sequence" if sequence
fetch=ARGV[3]=="fetch"
atomic=ARGV[3]=="atomic"
regexp=ARGV[3]=="regexp"
units=ARGV[3]=="units"
arrays=ARGV[3]=="arrays"
mixed=ARGV[3]=="mixed"
require_relative "composite" if mixed
checker=(regexp || atomic) ? "RegexpConstant.lean" : mixed ? "Composite.lean" : arrays ? "DocumentFields.lean" : units ? "UnitConstant.lean" : "LiteralConstant.lean"
if classes
  checker="ClassList.lean"
  resolver=ClassList.new(base)
  names={}
elsif table
  checker="TableLiteral.lean"
  names={table:"::Hash[::Symbol, ::Hash[::Symbol, ::String]]",records:"::Array[::Hash[::String, ::String | ::Array[::String]]]"}
elsif sequence
  checker="StringSequence.lean"
  names={sequence:"::Array[::String]"}
elsif fetch
  checker="FetchConstant.lean"
  names={fetch: "::String"}
elsif atomic
  names={float_node:"::Float",frozen_string:"::String"}
elsif regexp
  names={regular_expression_node:"::Regexp"}
elsif mixed
  names={}
elsif arrays
  names={frozen_strings:"::Array[::String]"}
elsif units
  names=%i[second seconds minute minutes hour hours day days].to_h{|n|[n,"::ActiveSupport::Duration"]}
  names.merge!(kilobyte:"::Integer",kilobytes:"::Integer")
end
facts=Hash.new{|h,k|h[k]=[]}
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  raw=File.read("#{app}/#{path}")
  tree=Prism.parse(raw)
  raise unless tree.success?
  sha=Digest::SHA256.hexdigest(raw)
  tree.value.statements.body.each do |decl|
    next unless Prism::ModuleNode===decl || Prism::ClassNode===decl
    owner="::"+decl.constant_path.slice.delete_prefix("::")
    next unless Prism::StatementsNode===decl.body
    decl.body.body.grep(Prism::ConstantWriteNode).each do |n|
      f={path:path,sha:sha,line:n.location.start_line,kind:n.value.type}
      v=n.value
      if classes
        f.merge!(resolver.analyze(v,owner)||{})
      elsif table
        f.merge!(TableLiteral.lower(v)||{})
      elsif sequence && (expr=StringSequence.lower(v))
        f.merge!(kind: :sequence,expr:expr,retained:true)
      elsif fetch && Prism::CallNode===v && !v.safe_navigation? && !v.block
        if v.name==:fetch && Prism::ConstantPathNode===v.receiver && v.arguments&.arguments&.one? &&
            Prism::SymbolNode===v.arguments.arguments.first && v.receiver.full_name
          parts=v.receiver.full_name.delete_prefix("::").split("::")
          name=parts.pop
          f.merge!(kind: :fetch,parent:JSON.generate(["::"+parts.join("::"),name]),
                   query:v.arguments.arguments.first.unescaped)
        elsif v.name==:freeze && !v.arguments && Prism::HashNode===v.receiver &&
            v.receiver.elements.all?{|e|Prism::AssocNode===e && Prism::SymbolNode===e.key && Prism::StringNode===e.value}
          f[:keys]=v.receiver.elements.map{|e|e.key.unescaped}
        end
      elsif atomic && Prism::CallNode===v && v.name==:freeze && !v.arguments && !v.block &&
          !v.safe_navigation? && Prism::StringNode===v.receiver
        f.merge!(kind: :frozen_string,receiver:v.receiver.slice)
      elsif mixed
        f.merge!(Composite.analyze(v,owner,facts,path,n.location.start_line)||{})
      elsif arrays && Prism::CallNode===v && v.name==:freeze && !v.arguments && !v.block &&
          Prism::ArrayNode===v.receiver && !v.receiver.elements.empty? &&
          v.receiver.elements.all?{|x|Prism::StringNode===x}
        f.merge!(kind: :frozen_strings,values:v.receiver.elements.map(&:unescaped),frozen:true)
      elsif units && Prism::CallNode===v && Prism::IntegerNode===v.receiver &&
          !v.arguments && !v.block && !v.safe_navigation? && v.receiver.slice.match?(/\A[1-9][0-9]*\z/)
        f.merge!(kind:v.name,raw:v.receiver.slice)
      end
      facts[[owner,n.name.to_s]]<<f
    end
  end
  [path,sha]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
def scan(src)
  RBS::Parser.parse_signature(src).last.flat_map do |d|
    next [] unless d.respond_to?(:members) && d.respond_to?(:name)
    d.members.grep(RBS::AST::Declarations::Constant).map{|c|[[d.name.to_s,c.name.to_s],c.type]}
  end
end
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
%w[decoded.json certificate.json].each{|f|FileUtils.cp("#{base}/#{f}",out)}
all={}
ledger=[]
Dir["#{out}/sig/**/*.rbs"].sort.each do |path|
  src=File.read(path)
  before=scan(src)
  edits=[]
  before.each do |key,t|
    next unless facts.key?(key) && facts[key].one? && t.is_a?(RBS::Types::Bases::Any)
    f=facts[key].first
    next unless ty=f[:inferred] || names[f[:kind]]
    raise if all.key?(key)
    all[key]=ty
    loc=t.location
    raise unless src[loc.start_pos...loc.end_pos]=="untyped"
    edits<<[loc.start_pos,loc.end_pos,ty]
    ledger<<f.merge(key:JSON.generate(key),target:path.delete_prefix(out+"/sig/"))
  end
  next if edits.empty?
  edits.reverse_each{|a,b,t|src[a...b]=t}
  File.write(path,src)
  after=scan(File.read(path))
  raise unless after.map{|k,t|[k,t.to_s]}==before.map{|k,t|[k,all.fetch(k,t.to_s)]}
end
decoded=Dir["#{out}/sig/**/*.rbs"].sort.flat_map{|path|scan(File.read(path))}
raise unless decoded.size==445
good=ledger.map do |r|
  hits=decoded.select{|k,t|JSON.generate(k)==r[:key]}
  raise unless hits.one?
  if fetch
    parent=JSON.parse(r.fetch(:parent))
    ds=decoded.select{|key,_|key==parent}
    fs=facts.fetch(parent)
    raise unless ds.one? && fs.one?
    r.merge!(available:[r[:parent]],parentType:ds.first.last.to_s,keys:fs.first.fetch(:keys))
  elsif mixed
    r[:available]=r[:vals].map{|a|a[:source]}.reject(&:empty?).uniq
    r[:available].each do |ref|
      ds=decoded.select{|key,t|JSON.generate(key)==ref}
      fs=facts.fetch(JSON.parse(ref))
      raise unless ds.one? && ds.first.last.to_s=="::String" && fs.one? && fs.first[:kind]==:string_node
    end
  end
  [r,[JSON.generate(hits.first.first),hits.first.last.to_s]]
end
bad=good.flat_map{|r,(k,t)|[[r,[k,"untyped"]],[r,[k+"!",t]]]}
if classes
  raise if good.empty?
  good.each do |r,d|
    bad << [r.merge(frozen:false),d]
    r[:active].each{|k|bad << [r.merge(active:r[:active]-[k]),d]}
  end
elsif table || sequence
  raise if good.empty?
  good.each{|r,d|bad << [r.merge(retained:false),d]}
elsif fetch
  raise if good.empty?
  good.each do |r,d|
    bad << [r.merge(available:[]),d] << [r.merge(keys:[]),d] << [r.merge(parentType:"untyped"),d]
  end
elsif regexp || atomic
  raise if good.empty?
  bad.concat(good.map{|r,d|[r.merge(kind:"string_node"),d]})
elsif mixed
  raise if ledger.empty?
  good.each do |r,d|
    bad<<[r.merge(frozen:false),d]<<[r.merge(vals:[]),d]
    bad<<[r.merge(vals:[{kind:"nil",source:""}]+r[:vals].drop(1)),d]
    r[:available].each{|k|bad<<[r.merge(available:r[:available]-[k]),d]}
  end
elsif arrays
  raise unless ledger.any?{|r|JSON.parse(r[:key])==["::EmbedProvider","PERMITTED_ATTRIBUTES"]}
  bad.concat(good.flat_map{|r,d|[[r.merge(frozen:false),d],[r.merge(values:[]),d],[r.merge(values:r[:values]+[nil]),d]]})
elsif units
  bad.concat(good.flat_map{|r,d|[[r.merge(raw:"not_decimal"),d],[r.merge(kind:"unknown"),d]]})
end
file="#{out}/constants.json"
File.write(file,JSON.generate(good+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,checker),file)
raise log[0,500] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*good.size+[false]*bad.size
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{},constants:good,requires:[classes ? "loaded stdlib and app class ancestry agrees with RBS, lexical lookup as resolved, ordinary Array#freeze and stable class identities" : table ? "recursive materialization at each alias write including descendants, retained means all affected postimages satisfy the bound" : sequence ? "standard string range expansion and Array plus/minus, all writes including aliases preserve string entries, no gap nil" : fetch ? "ordinary Hash#fetch, exact parent resolution, frozen symbol to string literal table" : atomic ? "float literal or ordinary String#freeze preserving receiver" : regexp ? "normal regexp literal evaluation produces Regexp" : mixed ? "ordinary freeze, exact prior constant lookup and homogeneous entries" : arrays ? "ordinary Array#freeze, stable element membership and string literal lowering" : units ? "Integer duration or byte extension dispatch at source site" : "literal shape","ordinary class/module scope, exact constant definition, initialized before read, no rebind","Prism literal shape corresponds to runtime value, RBS parser and name resolution"]}))
p [facts.size,good.size,bad.size,ledger.map{|r|r[:kind]}.tally,decoded.count{|_,t|t.to_s=="untyped"}]
