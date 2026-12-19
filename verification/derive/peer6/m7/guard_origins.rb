def guard_origins(root,app,projection,rows,rules,seeds,rev)
  sources={
    "leaf6"=>"77f89225cbd4169db949d834aa1b3b139bbab70c07eaf072eaf35893c2d492fb",
    "book5"=>"678da363c7db0c94d8f1efc90d78bbf5ea219f00c38782b3e20ed669de1c5890",
    "dj1"=>"cbebdba998263b6f6e846f90b90c60e3ae6bb561d5160b47df64c3487631f3a7",
    "lg2"=>"8d74350333d6e0c45ada5e237567a711ace748070167bed96e166c8824deb795",
    "reread"=>"07d70d2825510ce39cd1449bb44815fa44c170803aa74700d0ea6e717bbaa9c1"}
  docs=sources.to_h do |stage,sha|
    j=pinned("#{root}/#{stage}/ledger.json",sha)
    (j["pins"]||j["files"]||{}).each do |path,digest|
      path="app/#{path}.rb" if stage=="dj1"
      verified("#{app}/#{path}",digest)
    end
    [stage,j]
  end
  pins={
    "app/controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
    "app/controllers/concerns/authentication/token_lookup.rb"=>"49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250",
    "app/models/page.rb"=>"4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde",
    "app/models/oauth/scoped.rb"=>"27308822b1faade4f9d91ae333a53496ef9cc4d5fd04e87111f072ecb38b1053"}
  pins.each{|file,sha|verified("#{app}/#{file}",sha)}
  log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(rev)},"lean","#{__dir__}/ShortExit.lean")
  raise log unless ok.success? && !log.include?("sorryAx")
  edges="#{root}/lg2/edges.json"
  pinned(edges,"8e56f74935f7e4bfd746574fd27b8fd79f0d201b52c7bbfd7de496d92f541a8d")
  verified("#{projection}/sig/oauth_request_value.rbs","bb8c32dacaeca9395474d281ba604386c5060ef13c4bc76a56c50ce0e334d6e9")
  log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path("#{root}/rv")},"lean","--run","#{__dir__}/RequestValue.lean",edges)
  raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last).sort==[554,571,622]
  add=lambda do |id,type,*needs|
    raise id.to_s if rules.key?(id)||rows.fetch(id-2)["type"]!=type||needs.empty?
    rules[id]={head:id,needs:needs,current:true,type:type,stage:"guard_origins"}
  end
  seeds[720001]=["bearer",pins,"standard request authorization, to_s and String capture or nil"]
  seeds[720002]=["short",pins,"standard present? returns Boolean, no nonlocal exit"]
  seeds[720003]=["short",pins,"StringInquirer predicate returns Boolean, nil receiver raises, stable dispatch"]
  seeds[720004]=["role",pins,"ordinary scope string or nil equality"]
  seeds[720005]=["render",pins,"standard body.content.to_s returns String on normal exit"]
  seeds[720006]=["reread",sources,docs["reread"].fetch("499").fetch("requires")]
  seeds[720007]=["request",sources,docs["lg2"]["requires"],"file-free OAuth request tree, no custom parsers"]
  add.call(148,"::String?",720001)
  add.call(116,"bool",148,151,720002)
  add.call(728,"bool",720004)
  add.call(110,"bool",113,149,728,720003)
  [774,775].each{|i|add.call(i,"::String",768,720005)}
  add.call(499,docs["reread"]["499"].fetch("ty"),720006)
  add.call(571,"::oauth_request_value",720007)
  book=docs["book5"]
  seeds[720008]=["book5",sources,book["common"],book["premises"].fetch("permit")]
  book["rules"].values_at(0,2).each do |entry|
    entry[4].each{|i,type|add.call(i.to_i,type,720008,*entry.last.grep(Integer))}
  end
  leaf=docs["leaf6"]
  seeds[720009]=["leaf6",sources,"literal title in Page override"]
  seeds[720010]=["leaf6",sources,leaf["premises"].fetch("human"),leaf["premises"].fetch("children")]
  seeds[720011]=["leaf6",sources,leaf["premises"].fetch("permit"),leaf["premises"].fetch("defaults")]
  {795=>[720009],416=>[720010,813,864],797=>[720011],863=>[720011]}.each do |id,deps|
    row=leaf["rules"].find{|r|r.first==id}
    add.call(id,row[2].fetch(id.to_s),*deps)
  end
  dj=docs["dj1"]
  dj["assumptions"].each{|id,p|seeds[730000+id.to_i]=["dj1",sources["dj1"],p]}
  dj["rules"].each{|id,(type,*deps)|add.call(id.to_i,type,*deps.map{|i|i>944 ? 730000+i : i})}
end
