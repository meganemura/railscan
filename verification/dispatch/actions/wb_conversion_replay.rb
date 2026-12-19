# Only a local interpretation of the changed spans. Never install the trial overload.
require "json"
require "digest"
require "tmpdir"
root,rbs,raw1,raw2,trial1,trial2,out=ARGV
raise unless ARGV.size==7
sha=->(p){Digest::SHA256.file(p).hexdigest}
raise if File.exist?(out)
raise unless sha[rbs+".json"]=="327ca2d566345bf6f8fafa85a7b8e7b3bad592a05d6a76d717e5fb8a18c10323"
raise unless sha[rbs+"/oauth/client_metadata_document.rbs"]=="13dc7981f0a63efccd526cf1f66cdb5bd6302de06d613664da7e38af46bdbe1b"
raise unless sha[rbs+"/embed_provider.rbs"]=="efaa08920e695d646df5d5b06c739fad0af5e22e9da910774a3bf145a3583329"
flow=JSON.parse(File.read(rbs+".json"))
raise unless flow["held"]==["tuple"]
sig=File.read(rbs+"/embed_provider.rbs")
slots=%w[build normalize_config].map do |m|
  arg=flow.fetch("rules").fetch(m).first
  raise unless sig.include?("private def self.#{m}: (::document_value #{arg})")
  [m,arg]
end
Dir.mktmpdir do |d|
  run=lambda do |tool,*args|
    env=tool=="wb_array_evidence" ? {"HOLD"=>""} : {}
    raise tool unless system(env,Gem.ruby,File.join(__dir__,tool+".rb"),*args)
    JSON.parse(File.read(args.last))
  end
  evidence=run.call("wb_array_evidence",root,trial1,trial2,d+"/e")
  gate=run.call("wb_constructor_gate",root,trial1,trial2,d+"/e",rbs,d+"/g")
  raise "withdrawn" unless ENV.fetch("HOLD","").empty? && gate["facts"].values.all?{|f|f["active"]}
  expected=evidence.fetch("facts").to_h{|f| [[evidence["path"],*f["span"]],f.fetch("bound")]}
  expected[[evidence["path"],{"line"=>191,"column"=>46},{"line"=>191,"column"=>75},"map"]]='::Array[(::String | "true" | "false" | "")]'
  raise unless expected.size==4
  checks=[[raw1,trial1],[raw2,trial2]].map do |old,new_path|
    delta=run.call("span_delta",old,new_path,d+"/delta")
    rows=delta.delete("drift")
    raise "nonlocal change" unless delta.values.all?(&:empty?) && rows.size==4
    actual=rows.to_h do |key,before,after|
      owner=key.last=="map" ? "::Array#map" : "::Kernel#Array"
      raise unless [before,after].all?{|x|x["method_decls"]==[owner] && x["kind"]=="typed"}
      [key,after.fetch("return_type")]
    end
    raise "unexpected conversion image" unless actual==expected
    [sha[old],sha[new_path]]
  end
  File.write(out,JSON.pretty_generate({slots:slots,flow:sha[rbs+".json"],gate:gate,
    alias_file:sha[rbs+"/oauth/client_metadata_document.rbs"],checks:checks,sites:expected.to_a,
    requires:flow.fetch("requires"),conditional:true,verified:false,rename:false}))
end
