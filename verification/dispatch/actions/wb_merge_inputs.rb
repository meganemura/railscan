require "rbs"
require "digest"
require "fileutils"
require "json"
base,out=ARGV
raise if File.exist?(out)
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-%w[press attrs content]).empty?
raise unless Digest::SHA256.file(base+"/leaf/editable.rbs").hexdigest=="8da0f4a8b76e3401a30f2fb5cea5b2af352939e1658482633049ae2124a46647"
raise unless Digest::SHA256.file(base+"/book.rbs").hexdigest=="95b463a283353fe4d0833c884605ffe1ae3adb8cbc12fad17188469199176d8a"
edit=File.read(base+"/leaf/editable.rbs")
book=File.read(base+"/book.rbs")
content,attrs=edit.lines.grep(/^  def edit: /).fetch(0).match(/leafable_params: (.+), \?leaf_params: (.+)\) \?\{/).captures
raise unless content.include?("::ActionController::Parameters") && attrs.start_with?("::Hash[")
raise unless edit.scan("untyped leaf_params").size==2
edit.gsub!("untyped leaf_params",attrs+" leaf_params") unless hold.include?("attrs")
edit.sub!("untyped leafable_params",content+" leafable_params") unless hold.include?("content")
book.sub!("untyped leaf_params",attrs+" leaf_params") unless hold.include?("press")
FileUtils.mkdir_p(out+"/leaf")
{"leaf/editable"=>edit,"book"=>book}.each do |stem,text|
  RBS::Parser.parse_signature(text)
  File.write(out+"/"+stem+".rbs",text)
end
exit if ENV["RAW"]=="1"
wide=attrs.sub("::String | ::Numeric","::Page | ::Section | ::Picture | ::String | ::Numeric")
%w[leaf page section picture].each do |stem|
  src=File.readlines(base+"/"+stem+".rbs")
  if stem=="leaf" && !hold.include?("press")
    idx=src.index{|l|l.start_with?("class ::Leaf::ActiveRecord_Associations_CollectionProxy ")} or raise
    create=src.each_index.find{|i|i>idx && src[i].start_with?("  def create!: ")} or raise
    raise unless src[create+2].include?("::Hash[::String, untyped]")
    src.insert(create+3,"             | (#{wide} attributes) -> ::Leaf\n")
  end
  types=stem=="leaf" ? (hold.include?("attrs") ? [] : [attrs,wide]) : (hold.include?("content") ? [] : [content])
  idx=src.index{|l|l.start_with?("  def update!: ")} or raise
  raise unless src[idx+2].include?("::Hash[::String, untyped]")
  src.insert(idx+3,*types.map{|t|"             | (#{t} attributes) -> true?\n"})
  RBS::Parser.parse_signature(src.join)
  File.write(out+"/"+stem+".rbs",src.join)
end
File.write(out+".json",JSON.pretty_generate({held:hold,
  press:"closed controller/test/demo calls and pinned String titles, ordinary merge and single association create!",
  attrs:"unchanged edit input, ordinary merge, no aliased writes through callbacks; rollback may yield nil",
  content:"only assignable permitted parameters or symbol-keyed string hashes; standard update! exits",
  verified:false,rename:false}))
