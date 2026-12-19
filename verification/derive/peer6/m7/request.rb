require_relative "correspond"
require "open3"
dir,root,out=ARGV
def pin(path,sha)
  bytes=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(bytes)==sha
  bytes
end
rows=JSON.parse(pin("#{dir}/input.json","e382a40651f558fe8fdf92e2767000cc8b0f3effc592a1951d01f2c286d25142"))
base=pin("#{dir}/all.tsv","a9290538dfe5dd878da37f276a935f5645bde7adfc2e0e2d26fd8a6fa9a9ef8d").lines
sha="9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d"
ast=Prism.parse(pin("#{root}/app/controllers/oauth/authorizations_controller.rb",sha))
raise unless ast.success?
owner="::Oauth::AuthorizationsController"
defs=definitions(ast.value)
Dir.mkdir(out)
types={515=>"::String?",499=>"::ActiveSupport::HashWithIndifferentAccess"}
ledger={}
types.each do |i,ty|
  o,s,m,k,t=base.fetch(i-1).chomp.split("\t")
  raise unless [o,s,k,t]==[owner,"false","return","untyped"]
  ds=defs.select{|a,n|a==owner && n.name.to_s==m}
  raise unless ds.one? && !ds.first.last.parameters
  a=Replay.new(sha)
  a.match(ds.first.last.body,rows.find{|r|r["line"]==i}.fetch("expr"))
  ledger[i]={method:m,sites:a.keys,ty:ty,requires:i==515 ? %w[same_lookup snapshot_preserved is_a_String] : %w[permit Parameters.to_h indifferent_merge]}
end
def scan(path)
  log,status=Open3.capture2e("lean","--run",File.join(__dir__,"ReRead.lean"),path)
  raise log unless status.success? && !log.include?("sorryAx")
  log.lines.last(2).map{|l|JSON.parse(l)}
end
raise unless scan("#{dir}/input.json")==[[515],[499]]
bad=rows.select{|r|types.key?(r["line"])}
bad.find{|r|r["line"]==515}.fetch("expr").dig("node","xs",0,"node","xs",1,"node","xs",0,"node","xs",1,"node")["arg"]="other"
call=bad.find{|r|r["line"]==499}.fetch("expr").dig("node","xs",0,"node","xs",0,"node")
call["arg"]=call.fetch("arg").sub(":to_h:",":to_hash:")
File.write("#{out}/mutated.json",JSON.generate(bad))
raise unless scan("#{out}/mutated.json")==[[],[]]
File.write("#{out}/ledger.json",JSON.pretty_generate(ledger))
[nil,515,499].each do |cut|
  slots=base.dup
  kept=ledger.reject{|i,_|i==cut}
  path="#{out}/#{cut||'all'}"
  text=kept.map do |i,row|
    slots[i-1]=slots[i-1].sub(/untyped$/,row[:ty])
    "  private def #{row[:method]}: () -> #{row[:ty]}\n"
  end.join
  File.write("#{path}.rbs","class #{owner}\n#{text}end\n")
  ds=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless ds.one? && ds.first.name.to_s==owner && ds.first.members.size==kept.size
  ds.first.members.zip(kept.values).each do |m,row|
    raise unless m.kind==:instance && m.visibility==:private && m.name.to_s==row[:method] &&
      m.overloads.one? && m.overloads.first.method_type.to_s=="() -> #{row[:ty]}"
  end
  File.write("#{path}.tsv",slots.join)
  data=slots.drop(1).map{|l|l.chomp.split("\t")}
  p [cut,data.count{|r|r.last!="untyped"},data.group_by{|r|r.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
