require_relative "forward_catalog"
app,prior,peer,out=ARGV
pin("#{peer}/Body.lean","ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef")
rows=JSON.parse(pin("#{prior}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
b,n=builder(prior)
proof=File.read("#{__dir__}/InitRead.lean")+"\nopen InitRead\n"
result=[]
DATA.each_line do |line|
  slot,sha=line.split
  row=rows.fetch(slot.to_i-2)
  owner=row["key"].first
  path="app/models/"+row["path"].sub(/\.rbs$/,".rb")
  parsed=Prism.parse(pin("#{app}/#{path}",sha))
  raise path unless parsed.success? && parsed.value.statements.body[0...-1].all?{|x|x.slice==%q{require "net/http"}}
  cls=parsed.value.statements.body.last
  raise owner unless Prism::ClassNode===cls && "::"+cls.constant_path.slice==owner
  methods=cls.body.body
  ctors=methods.grep(Prism::DefNode).select{|x|x.name==:initialize}
  raise unless ctors.one?
  ctor=ctors.first
  raise if ctor.receiver || ctor.parameters.slice!="url" || !ctor.body.body.one?
  write=ctor.body.body.first
  raise unless Prism::InstanceVariableWriteNode===write && write.name==:@url &&
    Prism::LocalVariableReadNode===write.value && write.value.name==:url && write.value.depth.zero?
  raise unless methods.count{|x|Prism::CallNode===x && x.slice=="attr_reader :url"}==1
  ms=b.build_instance(n.fetch(owner)).methods
  init,get=ms.fetch(:initialize),ms.fetch(:url)
  raise unless init.defined_in.to_s==owner && init.accessibility==:private && bound(get,owner)
  raise unless init.method_types.map(&:to_s)==["(::String url) ?{ (?) -> untyped } -> void"] &&
    get.method_types.map(&:to_s)==["() ?{ (?) -> untyped } -> ::String"]
  deps=[["initialize","return","void"],["initialize","url","::String"],["url","return","::String"]].map do |m,k,t|
    hits=rows.select{|r|r["key"]==[owner,"false",m,k] && r["decoded"]==t}
    raise unless hits.one?
    hits.first["line"]
  end
  raise unless deps.first==slot.to_i
  proof << <<~LEAN
    theorem init#{slot} {w n v w' m r} {s post later last : State} (x : String)
        (input : Body.read s.locals "url" = .str x)
        (init : run w n (ctor "@url" "url") s = (.normal v,post))
        (stable : Body.read later.heap "@url" = Body.read post.heap "@url")
        (get : run w' m (reader "@url") later = (.normal r,last)) :
        v = .str x ∧ r = .str x ∧ r = v ∧ last = later :=
      composed (P := fun t => t = .str x) input init stable get
    #print axioms init#{slot}
  LEAN
  result<<{owner:,path:,sha:,deps:,rhs:write.slice,actual:"::String",rbs:"void",
    assumes:"String binding, same object, stable field, original reader dispatch"}
end
Dir.mkdir(out)
File.write("#{out}/Check.lean",proof)
abort unless system({"LEAN_PATH"=>File.absolute_path(peer)},"lean","#{out}/Check.lean")
File.write("#{out}/init.json",JSON.generate(result))
__END__
582 e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74
836 189228f7e5172129c3e739c3ad7c5a74ecb468647a6956f16c57143909deaec9
