require_relative "forward_catalog"
app,prior,peer,reads,loofah,out=ARGV
pin("#{peer}/Body.lean","ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef")
rows=JSON.parse(pin("#{prior}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
results=JSON.parse(pin(reads,"eb631a2ab0a2e2ccddcf5d7e5325a9c1654eb768fe12b2d97f6f35d7312086eb"))
b,n=builder(prior)
def nodes(bytes)
  ast=Prism.parse(bytes)
  raise unless ast.success?
  xs=[ast.value]
  xs.each{|x|xs.concat(x.compact_child_nodes)}
  xs
end
def strings(xs,name)
  cs=xs.grep(Prism::ConstantWriteNode).select{|x|x.name==name}
  raise unless cs.one?
  v=cs.first.value
  raise unless Prism::CallNode===v
  ar=v.name==:freeze ? v.receiver : v.arguments.arguments.first
  raise unless Prism::ArrayNode===ar && ar.elements.all?{|x|Prism::StringNode===x}
  ar.elements.size
end
DATA.each_line do |line|
  id,path,sha=line.split
  row=rows.fetch(id.to_i-2)
  owner=row["key"].first
  raise unless row["key"]==[owner,"false","initialize","return"] && row["decoded"]=="void"
  m=b.build_instance(n.fetch(owner)).methods.fetch(:initialize)
  raise unless m.defined_in.to_s==owner && m.accessibility==:private && m.method_types.one? &&
    m.method_types.first.type.return_type.to_s=="void"
  xs=nodes(pin("#{app}/#{path}",sha))
  ds=xs.grep(Prism::DefNode).select{|x|x.name==:initialize && !x.receiver}
  raise unless ds.one?
  body=ds.first.body.body
  tail=body.last.slice
  evidence={path:,sha:,tail:,rbs:"void",owner:,deps:[id.to_i],assumes:"normal tail reached, standard dispatch, pinned constants stable"}
  case id.to_i
  when 248
    raise unless body.map(&:slice)==["@documents = {}","@connections = []","@unreachable_addresses = []"]
    evidence.merge!(actual:"empty Array",rule:"InitEmpty.atExit")
  when 293
    raise unless tail=="@attributes = (attributes || PERMITTED_ATTRIBUTES) & PERMITTED_ATTRIBUTES"
    raise unless rows.fetch(287)["decoded"]=="::Array[::String]?"
    evidence.merge!(actual:"::Array[::String]",rule:"intersect",allowed:strings(xs,:PERMITTED_ATTRIBUTES),deps:[293,289])
  when 332
    safe=nodes(pin("#{loofah}/lib/loofah/html5/safelist.rb","155b8e7ac1bdd9cbdcf8a28977fbf26e61c518d664b8c5e4dfb5c7ee47919034"))
    raise unless tail.delete("\\").split.join(" ")=="self.attributes = Loofah::HTML5::SafeList::ACCEPTABLE_ATTRIBUTES.to_a + MEDIA_ATTRIBUTES + %w[ data-action ]"
    evidence.merge!(actual:"::Array[::String]",rule:"setter",base:strings(safe,:ACCEPTABLE_ATTRIBUTES),media:strings(xs,:MEDIA_ATTRIBUTES))
  when 445
    raise unless tail=="@id_counts = Hash.new(0)"
    evidence.merge!(actual:"empty Hash, default 0",rule:"counts")
  when 652
    raise unless tail=="super(description || code.to_s)"
    evidence.merge!(actual:owner,rule:"exception",requires:"Exception#initialize returns self")
  else raise
  end
  results<<evidence.transform_keys(&:to_s)
end
raise unless results.map{|x|x["deps"].first}.sort==rows.select{|r|r["key"][2..]==["initialize","return"]}.map{|r|r["line"]}
Dir.mkdir(out)
%w[InitEmpty InitTail].each do |file|
  abort unless system({"LEAN_PATH"=>File.absolute_path(peer)},"lean","#{__dir__}/#{file}.lean")
end
File.write("#{out}/tails.json",JSON.generate(results))
p results.map{|x|x["actual"]}
__END__
248 test/test_helpers/client_metadata_document_test_helper.rb b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6
293 app/models/embed_provider.rb 8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec
332 app/models/html_scrubber.rb 27ff4884f8494ca26bd2970033dfbc56096e118d23d3d4b7b8f57f0bbb02ae84
445 lib/markdown_renderer.rb d184acf52ca069889ad8fa1ec674d470bb03ef7b60941a653cfd6ebbd4998bbe
652 app/models/oauth/error.rb 3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072
