require_relative "forward_catalog"
require "prism"
require "rubygems/package"
app,gem_path,root,core,out=ARGV
pin(gem_path,"bae298bda01db95788a4d6452f1670a3d198c6716c8d3727db9a95533deb7b7b")
raise unless File.read("#{app}/Gemfile.lock").include?("front_matter_parser (1.0.1)")
Dir.mkdir(out)
Gem::Package.new(gem_path).extract_files("#{out}/parser")
$LOAD_PATH.unshift(File.expand_path("#{out}/parser/lib"))
require "front_matter_parser"
def nodes(src)
  tree=Prism.parse(src)
  raise unless tree.success?
  all=[tree.value]
  all.each{|n|all.concat(n.compact_child_nodes)}
end
src=DATA.to_h{|line|hash,path=line.split;[path,pin("#{app}/#{path}",hash)]}
test=nodes(src.fetch("test/controllers/pages_controller_test.rb"))
fn=test.grep(Prism::DefNode).find{|n|n.name==:sample_page_leaf}
raise unless fn.parameters.slice=="markdown" && fn.body.slice.include?("Page.new(body: markdown)")
callers=test.grep(Prism::CallNode).filter_map do |n|
  next unless n.name==:sample_page_leaf
  raise unless !n.receiver && n.arguments.arguments.one?
  Prism::StringNode===n.arguments.arguments.first ? "::String" : "unknown"
end
raise unless callers.size==5
demo=src.fetch("app/models/demo_content.rb")
raise unless demo.include?('front_matter["class"] == "Section"') &&
  demo.include?('Section.new(body: front_matter.content, theme: front_matter["theme"])') &&
  demo.include?('Page.new(body: front_matter.content)')
docs=Dir.glob("#{app}/app/assets/markdown/demo/*.md").sort.map do |file|
  parsed=FrontMatterParser::Parser.parse_file(file)
  {source:file.delete_prefix(app+"/"),sha:Digest::SHA256.file(file).hexdigest,
   sectionCase:parsed["class"]=="Section",body:"::"+parsed.content.class.name,
   theme:parsed["theme"].nil? ? "nil" : "::"+parsed["theme"].class.name}
end
raise unless docs.size==14 && docs.count{|d|d[:sectionCase]}==1
raise unless src["app/models/account.rb"].include?("serialize :embed_providers, coder: JSON")
raise unless src["app/models/first_run.rb"].include?("Account.create!(name: ACCOUNT_NAME, embed_providers: EmbedProvider::DEFAULTS)")
def literal(src,key)
  nodes(src).grep(Prism::ConstantWriteNode).find{|n|n.name==key}.value
end
name=literal(src["app/models/first_run.rb"],:ACCOUNT_NAME)
raise unless Prism::StringNode===name
defaults=literal(src["app/models/embed_provider.rb"],:DEFAULTS)
raise unless defaults.name==:freeze && Prism::ArrayNode===defaults.receiver
records=defaults.receiver.elements.map do |row|
  raise unless Prism::HashNode===row
  row.elements.map do |pair|
    v=pair.value
    atom=case v
    when Prism::StringNode then "text"
    when Prism::ArrayNode then {strings:{items:v.elements.map{|x|Prism::StringNode===x}}}
    else "other"
    end
    [Prism::StringNode===pair.key,atom]
  end
end
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
file="#{out}/sig/account.rbs"
text=pin(file,"fdfb3052ca892ec29350971bc4c960060a2021e5dc7ceb3afa16049faa1543f1")
type="::Array[::Hash[::String, ::String | ::Array[::String]]]"
raise unless text.sub!(/^(  def self\.create!: .*?\?embed_providers: )untyped/){$1+type}
File.write(file,text)
b,map=builder(out)
slots=lambda do |owner,key|
  m=b.build_singleton(map.fetch("::"+owner)).methods.fetch(key)
  raise unless bound(m,"::"+owner)
  rows=m.method_types.select{|x|x.type.optional_keywords.any? && x.type.required_positionals.empty? && x.type.required_keywords.empty? && !x.block&.required}
  raise unless rows.one?
  rows.first.type.optional_keywords.transform_values(&:type)
end
project=lambda do |owner|
  slots.call(owner,:new).slice(:body,:theme).map do |k,t|
    {key:k,atoms:RBS::Types::Optional===t ? [t.type.to_s,"nil"] : [t.to_s]}
  end
end
attributes=slots.call("Account",:create!)
packet={docs:docs,page:project.call("Page"),sectionCase:project.call("Section"),callers:callers,
  name:attributes.fetch(:name).to_s,recordType:attributes.fetch(:embed_providers).to_s,records:records}
bad=[packet.merge(docs:[]),packet.merge(records:records+[[[true,"other"]]]),
  packet.merge(callers:callers+["unknown"]),packet.merge(recordType:"untyped"),
  packet.merge(docs:docs+[{sectionCase:true,body:"::String",theme:"::Integer"}])]
path="#{out}/cases.json"
File.write(path,JSON.generate([packet]+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/ExpressionInput.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]+[false]*bad.size
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
__END__
8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec app/models/embed_provider.rb
b9c2a1a362d066a43ac8fcc9cbe7a9c58b1439e28dc531b6c46dd635d17210dc app/models/account.rb
e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756 app/models/demo_content.rb
e29c974597e2fe507631b5373d6a73335d565347bc8720f1444a42a30e410e2c test/controllers/pages_controller_test.rb
187ccb11baba60cad7308244149a2a44696f9b75da4a6dc199bd7c39831e9944 app/models/first_run.rb
