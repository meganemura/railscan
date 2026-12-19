require_relative "mint_replay"
root,ir,table,out=ARGV
base=pin(table,"16ed24a136c20676271e4b5e99b6f92bd1ebccf6cc7de0262b64e06c7f98c39f").lines
rows=JSON.parse(pin(ir,"e382a40651f558fe8fdf92e2767000cc8b0f3effc592a1951d01f2c286d25142"))
pin("#{root}/db/schema.rb","2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408")
pin("#{root}/app/models/oauth/access_token.rb","697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef")
sources={}
[
  ["models/oauth/authorization_code/redemption","2e44db437195af2cbc9cb65618785dc43b1834fb6eaeb6797fff05cfb4d4f0a7",[487,492,493]],
  ["controllers/oauth/tokens_controller","4c152a7a555e9fdc18c2366db484480beb16b0bfe7f5157713b0dd256bbe7a76",[760]]
].each do |file,sha,ids|
  ast=Prism.parse(pin("#{root}/app/#{file}.rb",sha))
  raise unless ast.success?
  ids.each do |i|
    o,s,m,k,t=base.fetch(i-1).chomp.split("\t")
    raise unless [s,k,t]==["false","return","untyped"]
    defs=definitions(ast.value).select{|a,n|a==o && n.name.to_s==m}
    raise unless defs.one?
    a=MintReplay.new(sha)
    a.match(defs.first.last.body,rows.find{|r|r["line"]==i}.fetch("expr"))
    sources[i]=a.keys
  end
end
edges=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |file|
  ast=Prism.parse(File.binread(file))
  raise file unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    if Prism::CallNode===n && n.name==:token_response
      raise if n.receiver || !file.end_with?("/controllers/oauth/tokens_controller.rb")
      edges<<n.location.start_line
    end
    stack.concat(n.compact_child_nodes)
  end
end
raise unless edges.sort==[54,71,78]
a="::Oauth::AccessToken"
r="::Oauth::RefreshToken"
tuple="[#{a}, #{r}]"
record="{ access_token: ::String?, token_type: ::String, expires_in: ::Integer, refresh_token: ::String?, scope: ::String? }"
# Inputs are projections of a relation, not a Cartesian product contract.
graph={
  487=>["(#{tuple} | nil)",[714,697,:frame,:transaction]],
  492=>[tuple,[487,:no_normal_reuse,:normal_prefix]],
  758=>["#{a}?",[492,637,721,697,:closed_calls,:unpack]],
  759=>["#{r}?",[492,637,721,697,:closed_calls,:unpack]],
  760=>[record,[758,759,456,700,:nil_raises,:scope_reader,:duration]]
}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({sites:sources,edges:edges,rules:graph,
  assumptions:%w[normal_dispatch matched_bindings no_local_escape stable_nominal_types
    standard_ary_conversion stable_readers no_reflective_call no_heap_reclassification]}))
[nil,*graph.values.flat_map(&:last).uniq].each do |cut|
  slots=base.dup
  enabled={}
  graph.each do |i,(ty,deps)|
    enabled[i]=i!=cut && deps.all? do |d|
      d!=cut && (graph.key?(d) ? enabled[d] : Symbol===d || base.fetch(d-1).split.last!="untyped")
    end
    next unless enabled[i]
    raise unless slots[i-1].end_with?("\tuntyped\n")
    slots[i-1]=slots[i-1].sub(/untyped$/,ty)
  end
  raise if cut && enabled[760]
  raise if [:frame,:transaction,714,697].include?(cut) && enabled.value?(true)
  path="#{out}/#{cut||'all'}"
  File.write("#{path}.tsv",slots.join)
  methods=[]
  methods<<["module","::Oauth::AuthorizationCode::Redemption","mint_tokens",["() -> #{graph[487][0]}"]] if enabled[487]
  methods<<["class","::Oauth::TokensController","token_response",["(#{a}, #{r}) -> #{record}","(nil, nil) -> bot"]] if enabled[760]
  text=methods.map{|kind,o,m,ts|"#{kind} #{o}\n  private def #{m}: #{ts.join("\n    | ")}\nend\n"}.join
  File.write("#{path}.rbs",text)
  ds=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless ds.size==methods.size
  ds.zip(methods).each do |decl,(kind,o,m,ts)|
    f=decl.members.first
    raise unless decl.class.name.split("::").last.downcase==kind && decl.name.to_s==o &&
      decl.members.one? && f.name.to_s==m && f.kind==:instance && f.visibility==:private &&
      f.overloads.map(&:method_type)==ts.map{|t|RBS::Parser.parse_method_type(t)}
  end
  data=slots.drop(1).map{|l|l.chomp.split("\t")}
  p [cut,data.count{|l|l.last!="untyped"},data.group_by{|l|l.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
