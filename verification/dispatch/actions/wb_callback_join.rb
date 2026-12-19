require_relative "wb_callback_pair"
require "json"
# Replay consistency check, not a proof of path exhaustiveness.
root,*paths=ARGV
CallbackPair.validate!(root)
raise unless paths.size==4
inputs=["nil","[(::String | nil), (::String | nil)]"]
proofs=paths.each_slice(2).with_index.map do |pair,i|
  receipt=JSON.parse(File.read(pair.first+".branch"))
  raise unless receipt==[["nil","[::String?, ::String?]"].fetch(i),Digest::SHA256.file(pair.first).hexdigest]
  reports=pair.map do |path|
    files=JSON.parse(File.read(path)).fetch("files")
    matches=files.select{|f|f.fetch("path")==CallbackPair::PATH}
    raise unless matches.one?
    calls=matches.first.fetch("calls").select{|r|r.fetch("start")=={"line"=>20,"column"=>20}}
    raise unless calls.one?
    row=calls.first
    raise unless row.fetch("end")=={"line"=>20,"column"=>68} && row.fetch("kind")=="typed"
    raise unless row.fetch("receiver_type")=="self" && row.fetch("method_decls")==["::OauthTestHelper#configure_mcp_server"]
    raise unless row.fetch("return_type")=="(::String | nil)"
    row
  end
  raise unless reports.last.fetch("arguments")==[{"node"=>"splat","type"=>inputs.fetch(i)}]
  raise unless reports.last.fetch("self_type")=="::ActiveSupport::TestCase"
  {arity:2*i,input:inputs.fetch(i),reports:pair.map{|p|Digest::SHA256.file(p).hexdigest}}
end
puts JSON.generate(source:CallbackPair::SHA,site:[20,20,68],branches:proofs,
  conditional_return:"(::String | nil)",invalidate_on:%w[host lookup contract setup_order alias_write reload],
  unknown:"other storage states or callback receivers",verified:false)
