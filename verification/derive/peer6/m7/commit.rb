require_relative "mint_replay"
require "open3"
dir,root,prior,out=ARGV
rows=JSON.parse(pin("#{dir}/input.json","e382a40651f558fe8fdf92e2767000cc8b0f3effc592a1951d01f2c286d25142"))
base=pin(prior,"98794ef47345c6dba79333772bf6c2b8c72ff2b86e6ab8232025e52af98ad8d2").lines
sha="2c522894ff48067a632a0cfd52544a94106d92c0f47a4b3d43080f6d2ade4395"
pin("#{root}/app/models/oauth/refresh_token.rb","57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88")
ast=Prism.parse(pin("#{root}/app/models/oauth/device_grant/redemption.rb",sha))
owner="::Oauth::DeviceGrant::Redemption"
ds=definitions(ast.value).select{|a,n|a==owner && n.name==:redeem!}
raise unless ast.success? && ds.one? && !ds.first.last.parameters
row=rows.find{|r|r["line"]==637}
a=MintReplay.new(sha)
a.match(ds.first.last.body,row.fetch("expr"))
def scan(path)
  log,status=Open3.capture2e("lean","-DmaxHeartbeats=2500000","--run",File.join(__dir__,"Commit.lean"),path)
  raise log unless status.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last)
end
raise unless scan("#{dir}/input.json")==[637]
bad=3.times.map do |i|
  r=JSON.parse(JSON.generate(row))
  body=r.dig("expr","node","xs",0,"node","xs",2,"node","xs")
  case i
  when 0 then body[0]["node"]["op"]="return"
  when 1 then body[3]["node"]["xs"][1]["node"]["arg"]="other"
  when 2 then body[2]["node"]["xs"][0]["node"]["arg"].sub!("generate!","other")
  end
  r
end
Dir.mkdir(out)
File.write("#{out}/bad.json",JSON.generate(bad))
raise unless scan("#{out}/bad.json")==[]
raise unless base[636].chomp.split("\t")==[owner,"false","redeem!","return","untyped"]
ty="([::Oauth::AccessToken, ::Oauth::RefreshToken] | nil)"
deps=[697,714]
File.write("#{out}/ledger.json",JSON.pretty_generate({637=>{sites:a.keys,depends:deps,requires:%w[ScopedTxn Final exact_dispatch stable_token_classes],ty:ty}}))
[nil,*deps].each do |cut|
  path="#{out}/#{cut||'all'}"
  slots=base.dup
  slots[cut-1]=slots[cut-1].sub(/\S+$/,"untyped") if cut
  keep=deps.all?{|i|slots[i-1].split.last!="untyped"}
  slots[636]=slots[636].sub(/untyped$/,ty) if keep
  File.write("#{path}.tsv",slots.join)
  member=keep ? "  def redeem!: () -> #{ty}\n" : ""
  File.write("#{path}.rbs","module #{owner}\n#{member}end\n")
  m,=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless m.name.to_s==owner && m.members.size==(keep ? 1 : 0)
  if keep
    f=m.members.first
    raise unless f.name==:redeem! && f.kind==:instance && f.overloads.one? &&
      f.overloads.first.method_type==RBS::Parser.parse_method_type("() -> #{ty}")
  end
  p [cut,slots.drop(1).count{|s|s.split.last!="untyped"}]
end
