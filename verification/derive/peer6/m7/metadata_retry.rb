require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,gemfile,prior,out=ARGV
pins={"#{app}/Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
      "#{app}/app/models/oauth/client_metadata_document.rb"=>"e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74",
      gemfile=>"b7460e177be9ee452dc610fe244113cd38a2f5e6d6717bc26dcf9fefb320da30"}
pins.each{|f,h|pin(f,h)}
files=Dir.chdir(app) do
  Dir.glob("test/**/*.rb").sort.filter_map do |f|
    bytes=File.binread(f)
    "#{Digest::SHA256.hexdigest(bytes)}  #{f}\n" if bytes.match?(/serve_metadata_document|resolve_hosts_to|@fake_http/)
  end
end
raise unless Digest::SHA256.hexdigest(files.join)=="ceb0d4d1d6aa435df37bbba19d7aab062988e803b18e0e594e03c7cad1e450ce"
a=JSON.parse(pin("#{prior}/decoded.json","88cb1e495b2f130fc1843f657ff4d08c66490d97985d7e0c6a8d9c1cd59adaac"))
e,d=JSON.parse(pin("#{prior}/certificate.json","1e37ad5b4bffcf5422f6fcca2fa6869346c180a32e9a788aed9b3d6656b6d8f9"))
raise unless e==d && a.fetch(573)["type"]=="::String"
log,ok=Open3.capture2e("lean",File.join(__dir__,"MetadataRetry.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
premises={1001=>"Surfguard 0.2.0 frozen string array; empty raises; stable each, equality and last",
  1002=>"normal nonlocal return via Timeout; rescued network exceptions raise or retry; no other exit",
  1003=>"fixed private callers, only parse(download), normal URL accessors, HTTPS host/port",
  1004=>"same test setup and teardown, standard mattr storage, complete writer set including doubles",
  1005=>"closed helper calls; url/code String, body nil or String, standard to_json; no external mutations",
  1006=>"fake response only from fetch or fallback, noncapturing scan, yielding normally without break",
  1007=>"only observed literal address writes and splats, no aliases mutating the collection"}
s="::String"
arr="::Array[::String]"
pair="[ ::String, ::String ]"
http="singleton(::Net::HTTP) | ::ClientMetadataDocumentTestHelper::FakeHttp"
app_rules={587=>[arr,1001],574=>[s,587],573=>[s,575,574,1002],585=>[s,573,1003]}
shared={596=>[http,1004],595=>["(#{http})",596],579=>["(#{http})",596],594=>["(#{http})",596]}
test_rules={237=>[s,1007],239=>["::String?",1005],240=>[s,1005],243=>[s,1005],
  242=>[pair,239,240,243],247=>["::Hash[::String, #{pair}]",242,1005],
  257=>[arr,1007],258=>[arr,247,1006],249=>["::Hash[::String, ::String]",1003,1004],
  250=>[s,1003,1004],252=>[s,1003,1004],254=>["::Integer",1003,1004],255=>["nil",1003,1004]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,files:files,premises:premises,
  app:app_rules,shared:shared,test:test_rules,withdrawal:"drop overlay on source or contract change; mapping manual"}))
apply_overlay(prior,out,a,e,d,app_rules.merge(shared).merge(test_rules))
