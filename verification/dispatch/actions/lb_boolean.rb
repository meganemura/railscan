# A conditional certificate for single-expression normal exits.
require "rbs"
require "prism"
require "digest"
require "json"
module ExitBool
  API=%w[::ActiveRecord::Core#present? ::NilClass#present? ::String#present?
    ::Integer#== ::BasicObject#!= ::ActiveRecord::Persistence#new_record?
    ::String#match? ::Kernel#nil? ::String#blank? ::NilClass#blank? ::Numeric#blank?].freeze
  def self.prove(n,calls,hold,proxy={})
    case n
    when Prism::AndNode,Prism::OrNode
      l=prove(n.left,calls,hold,proxy)
      r=prove(n.right,calls,hold,proxy)
      l && r && {stop:Prism::AndNode===n ? false : true,left:l,right:r}
    when Prism::TrueNode,Prism::FalseNode
      {literal:n.slice}
    when Prism::CallNode
      return if n.safe_navigation? || n.block
      loc=n.location
      rows=calls.select{|c|c["method_name"]==n.name.to_s &&
        c["start"].values_at("line","column")==[loc.start_line,loc.start_column] &&
        c["end"].values_at("line","column")==[loc.end_line,loc.end_column]}
      return unless rows.one? && rows.first["kind"]=="typed"
      c=rows.first
      ds=c["method_decls"]
      receiver=c["receiver_type"]
      if n.name==:any? && !n.arguments && proxy.key?(receiver) && ds==[receiver+"#any?"]
        return if hold.include?("CollectionProxy#any?") || !(ds & hold).empty?
        return c.slice("start","end","receiver_type","method_decls").merge("parent"=>proxy[receiver],"contract"=>"CollectionProxy#any?")
      end
      return if !ds || ds.empty? || !(ds-API).empty? || !(ds & hold).empty?
      c.slice("start","end","receiver_type","method_name","method_decls")
    end
  end
end
if $PROGRAM_NAME==__FILE__
  root,out=ARGV
  path="app/models/story.rb"
  source=File.join(root,path)
  report=File.join(root,"projection.json")
  sig=File.join(root,"sig/sigfactory/story.rbs")
  hashes=[source,report,sig].to_h{|p|[p,Digest::SHA256.file(p).hexdigest]}
  raise unless hashes[source]=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
  file=JSON.parse(File.read(report))["files"].find{|f|f["path"]==path}
  raise unless file["status"]=="typed" && file["unchecked"]==[]
  ast=Prism.parse_file(source)
  raise unless ast.success?
  body=ast.value.statements.body.find{|n|Prism::ClassNode===n && n.name==:Story}.body.body
  rbs=File.read(sig)
  proofs={}
  pending=[]
  body.grep(Prism::DefNode).each do |m|
    next if m.receiver
    pattern=/^(  (?:private )?def #{Regexp.escape(m.name.to_s)}: .* -> )untyped$/
    next unless rbs.scan(pattern).one?
    pending<<m.name
    next unless Prism::StatementsNode===m.body && m.body.body.one?
    proof=ExitBool.prove(m.body.body.first,file["calls"],ENV["HOLD"].to_s.split(","))
    next unless proof
    proofs[m.name]=proof
    rbs.sub!(pattern){$1+"bool"}
  end
  # Additional normal exits under the Rails time column contract.
  # Nil >= rhs raises, whereas nil && rhs returns nil.
  time="::ActiveSupport::TimeWithZone"
  body.grep(Prism::DefNode).each do |m|
    next unless pending.include?(m.name) && !m.receiver && Prism::StatementsNode===m.body && m.body.body.one?
    n=m.body.body.first
    case n.slice
    when "created_at >= RECENT_DAYS.days.ago"
      sig_type="bool"
      deps=["time_comparison","nil_missing_raises"]
      gates=["nil raises","time >= returns bool"]
    when "created_at && created_at > 1.hour.ago && !subhead?"
      next unless proofs.key?(:subhead?)
      sig_type="bool?"
      deps=["time_comparison","Story#subhead?","standard_negation"]
      gates=["nil returns nil","time > false returns false","negate boolean"]
    else next
    end
    next unless (deps & ENV["HOLD"].to_s.split(",")).empty?
    rows=file["calls"].select{|c|c["start"]["line"]==n.location.start_line}
    next unless rows.any?{|c|c["start"]["column"]==n.location.start_column && c["method_decls"]==["::Story#created_at"] && c["return_type"]=="("+time+" | nil)"}
    cmp=rows.find{|c|%w[>= >].include?(c["method_name"])}
    next unless cmp
    if sig_type=="bool"
      next unless cmp["kind"]=="no_method" && cmp["receiver_type"]=="("+time+" | nil)"
    else
      next unless cmp["method_decls"]==["::Comparable#>"] && rows.any?{|c|c["method_decls"]==["::Story#subhead?"]}
    end
    proofs[m.name]={gates:,deps:,cmp:,type:sig_type}
    raise unless rbs.sub!(/^(  def #{Regexp.escape(m.name.to_s)}: .* -> )untyped$/){$1+sig_type}
  end
  RBS::Parser.parse_signature(rbs)
  File.write(out,rbs)
  p [pending.size,proofs.keys]
  File.write(out+".json",JSON.generate({hashes:,pending:,proofs:,assume:%w[complete_dispatch stable_declarations standard_contracts matching_checker_inputs no_nonlocal_exit],verified:false,rename:false}))
end
