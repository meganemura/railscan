def accessor_origins(root,app,projection,rows,rules,seeds)
  ledger=pinned("#{projection}/ledger.json","5ba3a34d765daa986f49aa400b4662a126698af63339db108526cf10e997ce72")
  evidence=pinned("#{root}/acfinal/ledger.json","0f91aeb755a68985f5b6afb6746369aa030c434405ba625324413e49311658ea")
  raise unless ledger["outside_slots"].map{|c|c["pair"]}==evidence["pairs"]
  ir="#{root}/acfinal/generate.json"
  pinned(ir,"0bd73711958a7e4cb058fda1cc5ca82de4a2fd6ef804d0aa02817d760346e899")
  log,ok=Open3.capture2e("lean","--run","#{__dir__}/Generate.lean",ir)
  raise log unless ok.success? && !log.include?("sorryAx") && log.lines.last.chomp=="::String"
  files={
    710001=>["app/models/oauth/token_generator.rb","2ddaf341ac1b98e783838060fa65c80cba0b9411026a7cc6839fa12837c55d55","fixed extend self and private generate, interpolation normal result"],
    710002=>["app/models/oauth/refresh_token/rotation.rb","d8ed546800a5baf5c32cbaca3cb38c2d71d819384476336affe0bba148a84f70","only own string payload, invalid or absent returns nil"],
    710003=>["app/models/oauth/device_grant.rb","8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52","Generate.Join and IR correspondence"]}
  files.each{|id,(path,sha,why)|verified("#{app}/#{path}",sha);seeds[id]=["producer",path,sha,why]}
  common=evidence.fetch("premises").dup
  seeds.fetch(710002)<<common.pop
  seeds[710004]=["bridge",common]
  add=lambda do |id,type,deps|
    raise id.to_s if rules.key?(id)||rows.fetch(id-2)["type"]!=type
    rules[id]={head:id,needs:deps,current:true,type:type,stage:"accessor"}
  end
  add.call(746,"::String",[710001,747])
  [742,743,744,745,748].each{|id|add.call(id,"::String",[746])}
  add.call(719,"::String?",[710002])
  add.call(627,"::String",[710003])
  ledger["outside_slots"].each_with_index do |c,i|
    pair=c.fetch("pair")
    path,sha,_=pair.fetch("definition")
    verified("#{app}/#{path}",sha)
    sources=pair.fetch("sources")
    deps=sources.map do |s|
      verified("#{app}/#{s.fetch("path")}",s.fetch("id").split(":").first)
      dep=s.fetch("dependency")
      {"generate_code"=>627,"retry_string_or_nil"=>719}.fetch(dep){Integer(dep.delete_prefix("slot:"))}
    end
    seeds[711000+i]=["sites",pair]
    ["","="].each do |suffix|
      key=[pair["owner"],"false",pair["name"]+suffix,"return"]
      matches=rows.select{|r|r["key"]==key}
      raise unless matches.one?
      add.call(matches.first["line"],suffix.empty? ? c["readType"] : c["output"],deps+[710004,711000+i])
    end
  end
end
