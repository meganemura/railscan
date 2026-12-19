require_relative "forward_catalog"
base,virtual,permit,book,core,out=ARGV
sites=JSON.parse(pin("#{virtual}/sites.json","497ea36426ad45c35bd4425229a0da7b228c76570804dfa83a135021fdd29a2d")).take(23)
flags=JSON.parse(pin("#{virtual}/accepted.json","c8b1ba6444aa523fa55ef959bedaa8292c6c3dbabbff5efd9717995902876bf6")).first
routes=JSON.parse(pin(permit,"32e69fee0f3cf82e0027b2d4fc821031fb7d4333590d2275c63373f108c93f93")).take(3)
cases=JSON.parse(pin(book,"381804e339d8f6bdc754370ff41610cd1b47aab4e7345d9f5a65b732a42cb4a4")).take(7)
b,map=builder(base)
calls=sites.zip(flags).map do |site,flag|
  key=site.fetch("packet").fetch("site")
  _,_,method,name=key
  owner="::"+name
  m=b.build_singleton(map.fetch(owner)).methods.fetch(method.to_sym)
  raise unless bound(m,owner)
  types=m.method_types.map(&:type)
  raise unless types.map{|t|t.return_type.to_s}.uniq.one?
  if flag
    proof={literals:{site:site}}
    param=false
  elsif row=routes.find{|r|r["site"]["packet"]["site"]==key}
    proof={forwarded:{row:row}}
    param=row["route"]!="fixture"
  else
    raise unless cases.all?{|c|c["form"]["site"]==key}
    proof={book:{cases:cases}}
    param=true
  end
  matches=m.method_types.select do |mt|
    t=mt.type
    next false if mt.block&.required || !t.required_keywords.empty?
    if param
      t.required_positionals.one? && t.required_positionals.first.type.to_s=="::ActionController::Parameters"
    else
      t.required_positionals.empty? && !t.optional_keywords.empty?
    end
  end
  raise key.inspect unless matches.one?
  fn=matches.first.type
  slots=fn.optional_keywords.map do |k,argument|
    ty=argument.type
    ty=ty.type if RBS::Types::Optional===ty # selected arguments are all non-nil
    arms=RBS::Types::Union===ty ? ty.types : [ty]
    {key:k.to_s,atoms:arms.map(&:to_s)}
  end
  {id:JSON.generate(key),owner:owner,method:method,param:param,result:fn.return_type.to_s,slots:slots,proof:proof}
end
inventory=sites.zip(flags).map do |e,ok|
  p=e["packet"]
  path,_,method,name=p["site"]
  route=ok ? "literal" : {"app/controllers/books_controller.rb"=>"book",
    "app/controllers/users_controller.rb"=>"direct","app/models/first_run.rb"=>"firstRun",
    "test/integration/oauth/authorization_code_flow_test.rb"=>"fixture"}.fetch(path)
  args=ok ? p["args"].map{|a|a.values_at("key","atom")} : []
  if route=="book"
    args=cases.flat_map{|r|r["form"]["args"].map{|a|a.values_at("key","atom")}}
  end
  {id:JSON.generate(p["site"]),owner:"::"+name,method:method,route:route,
   args:args}
end
raise unless inventory.size==23 && inventory.uniq.size==23
batch={inventory:inventory,calls:calls}
bad=[batch.merge(calls:calls.drop(1)),batch.merge(calls:calls.reverse),batch.merge(inventory:inventory*2,calls:calls*2)]
calls.each_index do |i|
  bad<<batch.merge(calls:calls.map.with_index{|c,j|i==j ? c.merge(result:"untyped") : c})
end
short=JSON.parse(JSON.generate(calls))
short[5]["proof"]["literals"]["site"]["packet"]["args"]=[]
bad<<batch.merge(calls:short)
missing=JSON.parse(JSON.generate(calls))
missing[1]["proof"]["book"]["cases"].pop
bad<<batch.merge(calls:missing)
Dir.mkdir(out)
file="#{out}/batches.json"
File.write(file,JSON.generate([batch]+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/ClassInput.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [calls.size,calls.count{|r|r[:param]},inventory.map{|k|JSON.parse(k[:id]).first.split("/").first}.tally,bad.size]
