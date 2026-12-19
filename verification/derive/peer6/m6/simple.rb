require_relative "../../bridge133"
root,ir,rbs,out=ARGV
raise unless %w[809c265b90769759df789ca930548ec63e6af0ad8d6c27de3472b9e46156f273 459a13d77247182d9f2494e44fb802c5d3e85711f747334c89dee921d3f34d4c].include?(Bridge133.sha(ir))
raise unless %w[4f5fbafd656c0b05d0853cfd8c7d05fdb82b9602788a04d6c3ca1c639753d59b 0c15c3686cd034670aa9c012a88116e8b1ce4dda1610fea4fb1b783bbfe05914 01663dc6e8530742e3275e1f18e7cfea1a8a78535f0c64ca81a63ef3e98041d6 6c486cca30c3b08157c78e3368dd4c9d58bdbc98d070359851c012c791310bf8 f97fcddd3785276bdc3d02268056f62f13bba90acd95c072ab959876b33202a6 ed4d071a656c404715b7fb1839e3cb073d0891e78101fdddfc09cd91e3d5bed2 25b74de7019d38f5b2de2077f206eb265fd62636894d7ecae5a1c4b24d1be325 ed2174c831c2c842914d48ee47669049e54f233515d72a54df875c5f67e796ea d2d8293025e7333773ee74c35afb38359329e6cd153faf5da214507a3acdfac7 2bb99a2c38ff35b90ec271ffde35476fbaeca7a425f583790a2ecf89a17e42d9 a68c9b24ea00c78685a70d8c6448b20d43581f0a730ac36648f60fdcaf36e0be 04761a57afb5eb80498fc8e7d80ec06bff4681f874b3cad4e77cf8210b2207b9 bc1f6387afe484fbc4ca5befd7ca235c21cb3edb6e2dccdf766029375a72b123 e342d23b0878ad6b41ae7ce254456e3016117d1ceb7a9036e580fbee8fced326 d9d577b731a70a646b3d4626d0f6c1fdbee587d413c0cc953f2551ac53687b44 3cf3f5a1778cb3558c2e5c4cb014dae41572a287c7577f2a3017ce11f8e67375 b76dd8d5254973ca309c83bf4dc34edc1a12290d359fd7502b984c4920b843b5 185423cb5a796de8154faedfdc20ab1f7211bf71edbbf16581b9b1620e97ef0c 8f9de075c6ad5cde009ae1e272d6f892b53574f69da2b3ae13fc2ae6a08adabd].include?(Bridge133.sha(rbs))
defs=Bridge133.inventory(root)
decls=RBS::Parser.parse_signature(File.read(rbs)).last
rows=JSON.parse(File.read(ir)).filter_map do |p|
  seq=p.dig("ir","node")
  next unless seq && seq["op"]=="seq" && seq["xs"].one?
  op=seq["xs"].first.fetch("node")
  next unless %w[true int].include?(op["op"]) ||
    (op["op"]=="call" && op["xs"].one? && op["xs"].first.dig("node","op")=="self")
  owner="::"+p.fetch("owner")
  name=p.fetch("name")
  raise if p.fetch("singleton")
  matches=defs.select { _1[:key]==[owner,"instance",name] }
  raise owner unless matches.one? && matches.first[:signature].empty?
  r=matches.first
  raise unless p.values_at("file","sha","line","start","stop")==[r[:path],r[:sha],*r[:site]]
  raise unless Bridge133.sha("#{root}/#{r[:path]}")==p["sha"]
  ms=decls.select { _1.name.to_s==owner }.flat_map(&:members).select { _1.kind==:instance && _1.name.to_s==name }
  raise owner unless ms.one? && ms.first.overloads.one?
  sig=ms.first.overloads.first.method_type.location.source
  b=r[:node].body.body
  raise unless b.one?
  n=b.first
  key=""
  if op["op"]=="call"
    raise unless Prism::CallNode===n && !n.receiver && !n.arguments && !n.block
    key=[r[:sha],n.location.start_offset,n.location.end_offset,n.name,0].join(":")
    raise unless p["sites"]==[key]
    allowed=case n.name
    when :disabled_invite_at?,:banned_at? then ["() -> (bool)"]
    when :id,:render then ["() -> ::String","() -> (::String)"]
    else
      raise unless name=="to_param"
      ["() -> (::String | nil)"]
    end
    raise unless allowed.include?(sig)
  elsif op["op"]=="int"
    raise unless Prism::IntegerNode===n && n.value.to_s==op["arg"]
  else
    raise unless Prism::TrueNode===n
  end
  {id:r[:slots].last[:id],slot:r[:slots].last[:index],ir:p.fetch("ir"),key:key,signature:sig,
   premise:key.empty? ? nil : n.name}
end
raise unless rows.size==18 && rows.map { _1[:slot] }.uniq.size==18
File.write(out,JSON.pretty_generate(rows))
