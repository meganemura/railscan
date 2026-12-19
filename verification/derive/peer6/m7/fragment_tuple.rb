require_relative "forward_catalog"
app,facts,base,rails,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
pin("#{base}/records.json","d1770d4bfd5e8720ef1d08cf3f1f3b7d717115113bf1b403b5b3616c0dd04932")
pin("#{rails}/cache_helper.rb","bb640855a632ad07643b59e7ba0a5992d234a9e515f4e957d48292aef21393a9")
pin("#{rails}/fragments.rb","1f7bfc8abaac6fee733c6a47e157522a4691fd1c77c91063eeafda07fc8d6175")
pin("#{app}/app/controllers/books_controller.rb","cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba")
b,n=builder(base)
def result(b,n,key,type)
  owner,name=key.split(/[.#]/)
  m=b.public_send(key.include?("#") ? :build_instance : :build_singleton,n.fetch(owner)).methods.fetch(name.to_sym)
  raise key unless m.accessibility==:public && m.method_types.map{|mt|mt.type.return_type.to_s}==[type]
  [key,m.defined_in.to_s,type]
end
rel="::Book::ActiveRecord_Relation"
scope=result(b,n,"::Book.accessable_or_published",rel)
edit=result(b,n,"::Book#editable?","bool?")
version=result(b,n,"::HtmlScrubber.cache_version","::String")
spec={
  "book"=>["local Book"],
  "[ @books, signed_in? ]"=>[scope,result(b,n,rel+"#with_attached_cover",rel),result(b,n,rel+"#ordered",rel),
    result(b,n,"::ApplicationController::HelperMethods#signed_in?","bool")],
  "[ @book, @book.editable?, HtmlScrubber.cache_version ]"=>[scope,"set_book and scalar find normal exit Book",edit,version],
  "[ leaf, leaf.book, leaf.book.editable?, HtmlScrubber.cache_version ]"=>["persisted Leaf",result(b,n,"::Leaf#book","::Book"),edit,version]
}
log,ok=Open3.capture2e("lean","--run","#{__dir__}/FragmentTuple.lean")
raise log unless ok.success? && !log.include?("sorryAx")
types=JSON.parse(log.lines.last)
sites=[]
f["templates"].each do |t|
  src=t["code"]
  next unless src && src.match?(/\bcache\b/)
  parsed=Prism.parse("def template_body\n#{src}\nend")
  raise t["path"] unless parsed.success?
  xs=[parsed.value]
  xs.each{|x|xs.concat(x.compact_child_nodes)}
  xs.grep(Prism::CallNode).select{|x|x.name==:cache && !x.receiver}.each do |x|
    raise unless x.block && x.arguments.arguments.one?
    arg=x.arguments.arguments.first.slice
    i=spec.keys.index(arg)
    raise arg unless i && File.read("#{app}/#{t["path"]}").include?("cache #{arg} do")
    sites<<{path:t["path"],arg:,type:types.fetch(i),deps:spec.fetch(arg),
      requires:"standard cache chain, empty head, stable receivers, ordinary digest, no custom array coercion"}
  end
end
raise unless sites.map{|s|s[:arg]}.sort==spec.keys.sort
Dir.mkdir(out)
file="#{out}/keys.rbs"
File.write(file,sites.each_with_index.map{|s,i|"type fragment_#{i} = #{s[:type]}\n"}.join)
decoded=RBS::Parser.parse_signature(File.read(file)).last.map{|d|d.type.to_s}
raise decoded.inspect unless decoded==sites.map{|s|s[:type]}
File.write("#{out}/sites.json",JSON.generate(sites))
p sites.size
