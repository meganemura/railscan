require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
manifest={}
refs=[]
paths.grep(/^app\//).each do |path|
  file=root+"/"+path
  manifest[path]=Digest::SHA256.file(file).hexdigest
  File.foreach(file).with_index(1){|line,i|refs << [path,i] if line.match?(/\b(highlight_searched_content|whole_word_matchers)\b/)}
end
raise unless refs==[19,22,31].map{|i|["app/helpers/searches_helper.rb",i]}+
  [17,21].map{|i|["app/views/leafables/show.html.erb",i]}
views=JSON.parse(File.read(full+"/facts.json")).fetch("views").select{|v|v["helpers"].include?("SearchesHelper")}
raise unless views.size==30 && views.all?{|v|v["helpers"].include?("PagesHelper")}
routes="config/routes.rb"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--",routes)
manifest[routes]=Digest::SHA256.file(root+"/"+routes).hexdigest
entries={"::PicturesController"=>[40,54,"picture"],"::PagesController"=>[40,55,"page"],"::SectionsController"=>[40,53,"section"],"::LeafablesController"=>[59,"leafable"]}
raise unless (entries.keys-views.map{|v|v["owner"]}).empty?
raise if entries.values.any?{|path|path.last=="leaf"}
sig=File.read(base+"/searches_helper.rbs")
leaf=File.read(base+"/leaf.rbs").include?("  include ::Leaf::Searchable\n")
matches=File.read(base+"/leaf/searchable.rbs").match?(/^  def matches_for_highlight: .* -> ::Array\[::String\]$/)
sanitize=sig.match?(/^  def sanitize_content: .* -> ::String\?$/)
rules={
  leaf:["entries","callback","scalar_id","no_ivar_overwrite"],
  terms:["private","searchable","matches"],
  content:["entries","simple_format","sanitize"],
  result:["branch","highlight","sanitize"]}
rules[:terms]+=rules[:leaf]
rules[:result]+=rules[:content]
hold << "searchable" unless leaf
hold << "matches" unless matches
hold << "sanitize" unless sanitize
live=rules.select{|_,deps|(deps & hold).empty?}.keys
def replace_one(s,a,b)
  raise a unless s.scan(a).one?
  s.sub(a,b)
end
changed=sig.lines.map do |s|
  if s.start_with?("  def highlight_searched_content:")
    s=replace_one(s,"untyped leaf","::Leaf leaf") if live.include?(:leaf)
    s=replace_one(s,"untyped content","::String? content") if live.include?(:content)
    s=replace_one(s," -> untyped\n"," -> ::String?\n") if live.include?(:result)
  elsif s.start_with?("  private def whole_word_matchers:") && live.include?(:terms)
    s=replace_one(s,"untyped terms","::Array[::String] terms")
  end
  s
end.join
RBS::Parser.parse_signature(changed)
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
File.write(out+"/searches_helper.rbs",changed)
File.write(out+".json",JSON.pretty_generate({boot:,manifest:,entries:,refs:,rules:,live:,hold:,
  assumptions:["only ordinary HTML show after SetBookLeaf lines 5-6,15",
    "scalar path id, dynamic ivar distinct from leaf, no later writes",
    "closed template and private callers, stable helper and concern lookup",
    "simple_format String, sanitize optional String, query unchecked",
    "matches signature relies on text highlight SQL, never first pick overload"],
  verified:false,rename:false}))
p live
