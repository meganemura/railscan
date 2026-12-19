def remaining_origins(root,dir,rows,rules,seeds)
  gaps=pinned("#{dir}/inventory.json","5641530ef570c474f9d81c311d8fea71ea89ea436f8bcbcdabf8afa2989052b2")
  nils=pinned("#{dir}/ledger.json","bba5f59129dc6579c6d29318324bf93f2bba9fc4473f40b9b358a19d1b1c0a33")
  events=pinned("#{root}/ajsret1/events.json","dd68938e928efd6500ef375cace1dd4f0b8127d2fb14bbd63acd1749927739b8")
  add=lambda do |id,type,stage,deps|
    raise [id,type].inspect if rules.key?(id)||deps.empty?||rows.fetch(id-2)["type"]!=type
    rules[id]={head:id,needs:deps.uniq,current:true,type:type,stage:stage}
  end
  seeds[760000]=["empty","ordinary def binding and argument setup; empty body lowers to nil"]
  seeds[760001]=["guard","NilGuard.valid for actual plugging: only nil early returns, no return in exception args, permitted raise"]
  seeds[760002]=["batch","standard block find_each; loaded and unloaded branches return nil, no nonlocal escape"]
  nils.each do |key,node|
    id=Integer(key)
    seeds[761000+id]=["source",node]
    add.call(id,"nil","nil_origin",[761000+id,760000+%w[empty guard batch].index(node.fetch("kind"))])
  end
  labels={}
  gaps.except("base","intermediate").each do |stage,items|
    raw=File.binread("#{root}/#{stage.delete_suffix('/arm0')}/ledger.json")
    doc=JSON.parse(raw)
    hash=Digest::SHA256.hexdigest(raw)
    items.each do |row|
      id,key,type=row.values_at("line","key","type")
      event=events.reverse.find{|e|e[1]==key}
      raise unless event.values_at(0,3,4)==[stage,type,hash] && row==rows.fetch(id-2)
      args=case stage
      when "cb1" then [doc.fetch("values").fetch(key.last(2).join(".")),"renderer callbacks"]
      when "cable2" then ["::User?",*doc.fetch("rules").fetch(id.to_s)]
      when "qi1/arm0" then ["::String?",1006,1007]
      else doc.fetch("rules").fetch(id.to_s)
      end
      ty,*deps=args
      inputs=deps.map do |x|
        next x if Integer===x && (2..944).cover?(x)
        premise=Integer===x ? doc.fetch("premises").fetch(x.to_s) : x
        ref=770000+(labels[[stage,x]] ||= labels.size+1)
        seeds[ref]=[stage,hash,premise]
        ref
      end
      add.call(id,ty,stage,inputs)
    end
  end
  # Additional obligations from the earlier inventory. Never reinstate
  # a previous version of an edited slot when the new contract fails.
  bridge=lambda do |id,ty,why,*inputs|
    seeds[780000+id]=["earlier",why,"pinned app tree from nil_origins"]
    add.call(id,ty,"earlier",[780000+id,*inputs])
  end
  bridge.call(451,"::Oauth::Client | nil","optional refresh token, singular client")
  bridge.call(555,"::Oauth::Client | nil","text guard then standard find_by",750004)
  bridge.call(570,"self | ::Oauth::Client | nil","cache skip nil, success self, uniqueness rescue find_by!, invalid rescue nil")
  bridge.call(572,"::Oauth::Client?","inclusion in Client, normal fresh/refresh or lookup",555,570)
  bridge.call(557,"::Symbol | nil","first truthy symbol across two find calls or nil")
  bridge.call(189,"::Integer","ordinary parameter to_i on normal exit")
  bridge.call(829,"bool","literal true assignment included in bool")
  bridge.call(404,"::Leaf::ActiveRecord_Relation","joins.where standard Leaf relation")
  bridge.call(402,"::Leaf::ActiveRecord_Relation","select without block on search relation, or none",404,400)
end
