def prior_rules(root,base,rows,rules,seeds)
  def verified(file,sha)
    raw=File.binread(file)
    raise file unless Digest::SHA256.hexdigest(raw)==sha
    raw
  end
  original=JSON.parse(verified("#{base}/run0/decoded.json","0d5ccf656da47d532d0960246366d818f799005264470e186ba68a0797f41434"))
  raise unless original.map{|r|r["key"]}==rows.map{|r|r["key"]}
  order=%w[tok2 ae1 render1 retry2]
  hashes=order.map{|s|Digest::SHA256.file("#{root}/#{s}/ledger.json").hexdigest}
  raise unless Digest::SHA256.hexdigest(hashes.join)=="647897b88cead05bc733cb85916be803fd88f9278c17e6d281c888427a04d297"
  sources=order.zip(hashes).to_h.merge(
    "sr3"=>"e3b208f98383c35aa28ee125c5ccd3b638a96d41b0fc4c3e7bc21cede0d2ab79",
    "shared"=>"6dd3eb550659a1377a0ac9abcd8423e5f8cd8180164e07e4653e56f150e3daba",
    "doc"=>"72b411485fc689d02a62aca53c799a2023e9c1e815a0a5a74843df051a2691ac")
  add=lambda do |id,type,deps,stage,digest|
    raise [stage,id].inspect if rules.key?(id)||!(2..944).cover?(id)||type=="untyped"||deps.empty?
    rules[id]={head:id,needs:deps,current:true,type:type,stage:stage,hash:digest}
  end
  sources.each_with_index do |(stage,digest),idx|
    doc=JSON.parse(verified("#{root}/#{stage}/ledger.json",digest))
    table=doc["rules"]||doc.fetch("app").merge(doc.fetch("shared"),doc.fetch("test"))
    labels={}
    table.each do |key,(type,*raw)|
      deps=raw.flatten.map do |arg|
        next arg if arg.is_a?(Integer) && (2..944).cover?(arg)
        label=arg.is_a?(String) ? arg : doc.fetch("premises").fetch(arg.to_s)
        ref=400000+idx*10000+(labels[arg] ||= labels.size+1)
        seeds[ref]=[stage,digest,arg,label]
        ref
      end
      add.call(Integer(key),type,deps,stage,digest)
    end
  end
  sha="ce1b5b985c062afaaa6ca92b4477db69aee9f960b718123c845d9ed3c390efe7"
  sat=JSON.parse(verified("#{base}/sat2/tests.json",sha)).first
  labels=JSON.parse(verified("#{base}/sat2/premises.json","da7dc112511e6f7efb9b6ee6d0ecb3622c1b182f1d5905d01dd52d9daa305e61")).invert
  inventory=verified("#{base}/turbo/all.tsv","912572c32e74766e8b577e7b8665fb4b3bbcd67bb2e633007c8418df8de4fa74").lines(chomp:true)
  sat.fetch("rules").each do |r|
    next if r["needs"].empty?
    id=r.fetch("head")
    *key,type=inventory.fetch(id-1).split("\t")
    raise unless r["current"] && key==rows.fetch(id-2)["key"] && sat.fetch("trace").include?(id)
    deps=r["needs"].map do |dep|
      next dep if (2..944).cover?(dep)
      ref=500000+dep
      seeds[ref]=["sat2",sha,dep,labels.fetch(dep)]
      ref
    end
    add.call(id,type,deps,"sat2",sha)
  end
end

def locate_roots(root,base_tsv,seeds)
  base=verified(base_tsv,"9ea193f98508bc21613b3682b50170ed74f822df90184ed89b7bac309efdb0d4").lines(chomp:true)
  attr=verified("#{root}/attr/five/all.tsv","37a436cd64d45d9246090eecae9831bca9f186ad2e6522f30cf563bdbd7516b7").lines(chomp:true)
  seeds.each do |id,entry|
    next unless entry.first=="external"
    _,key,type=entry
    raise unless attr.fetch(id-1).split("\t")==key+[type]
    entry << (base.fetch(id-1).split("\t")==key+[type] ? "base" : "attr/five")
  end
end
