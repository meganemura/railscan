require "digest"
require "json"
require "fileutils"
require "rbs"
require "prism"
root,full,prior,out=ARGV
raise if File.exist?(out)
source="app/models/demo_content.rb"
src=File.read("#{root}/#{source}")
sha=Digest::SHA256.hexdigest(src)
raise unless sha=="e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756"
facts=File.read("#{full}/facts.json")
raise unless Digest::SHA256.hexdigest(facts)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless JSON.parse(facts).dig("inputs","files",source)==sha
pins=%w[book leaf page demo_content].zip(%w[
cc55aa7bdd45190c7bab05e654e96fc9328bd7d85941dfb360340671070915bb
8450031e92baac47ffcc55615ee2ea0b0edee4674441378592fd4ae7c819a527
66e615c9b8b7b380e6a207f1c2d449f5f3e55c98efbe38ef2a32065ef5cf4613
11216e15faca21df50b2cb8636ae487054a8dbca544706dcd33818571390f50c]).to_h
pins.each { |k,v| raise unless Digest::SHA256.file("#{prior}/#{k}.rbs").hexdigest==v }
# Source-pinned transfer graph. Every private incoming call is an obligation.
nodes=[Prism.parse(src).value]
nodes.each { nodes.concat(_1.compact_child_nodes) }
incoming={load_markdown_pages:5,load_markdown_page:25,load_section:23,attach_images:26,localize_ref_links:31}
incoming.each do |name,line|
  sites=nodes.grep(Prism::CallNode).select { _1.name==name }
  raise unless sites.one? && !sites.first.receiver && sites.first.location.start_line==line
end
entry=["closed private entries","DemoContent.create_book:4","Book"]
press=entry+["load_markdown_pages:5","Book#press"]
page=press+["load_markdown_page:25","Leaf#page"]
each=entry+["load_markdown_pages:5","Book#leaves","Leaf::CollectionProxy#pages","Leaf::Relation#each:31"]
update=["Page#update!","nil raises before update","rollback may return nil"]
plans={
 load_section:["::Leaf",press+["load_section:23"]],
 load_markdown_page:["::Page?",page],
 attach_images:["bool?",page+["attach_images:26","update!:57"]+update],
 localize_ref_links:["bool?",each+["Leaf#page","localize_ref_links:31","update!:78"]+update],
 load_markdown_pages:["::Array[::Leaf]",each],
 create_manual:["::Array[::Leaf]",each+["load_markdown_pages:return"]]
}
text=File.read("#{prior}/demo_content.rbs")
fresh=[]
if ENV["FRESH_ROLE"]=="1"
  files=JSON.parse(facts).fetch("inputs").fetch("files")
  sources=files.select { |p,_| p.start_with?("app/models/") && p.end_with?(".rb") }
  raise unless sources.size==45
  sources.each { |path,d| raise unless Digest::SHA256.file("#{root}/#{path}").hexdigest==d }
  fresh=["Page.new:35","Book#press:14","Hash#merge:15","Leaf#leafable=",
    "Leafable::TYPES","delegated_type reader","callback preserves role and target",
    "Positionable#insert_at_default_position","Leaf::Searchable#create_in_search_index",
    "Positionable#rebalance_positions","no reload or association reset"]
  # The stronger result is local to this constructor call. Preserve the
  # nullable reader contract at every other site and on revocation.
  unless fresh.include?(ENV["REVOKE"])
    plans[:load_markdown_page]=["::Page",page+fresh]
  end
end
changes=plans.reject { |_,(_,ids)| ids.include?(ENV["REVOKE"]) }
held=plans[:load_markdown_page].first=="::Page?" && ENV["HOLD_NULLABLE"]=="1" ? {load_markdown_page:"Page? used as nonnil at line 27; internal union retained"} : {}
changes=changes.except(*held.keys)
changes.each do |name,(type,_)|
  defs=RBS::Parser.parse_signature(text).last.first.members.select { _1.respond_to?(:name) && _1.name==name }
  raise unless defs.one? && defs.first.overloads.one? && defs.first.kind==:singleton
  loc=defs.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]=type
end
RBS::Parser.parse_signature(text)
FileUtils.cp_r(prior,out)
File.write("#{out}/demo_content.rbs",text)
File.write(out+".json",JSON.pretty_generate({source:,sha:,pins:,boot:Digest::SHA256.hexdigest(facts),
 incoming:,fresh:,plans:,held:,changes:,verified:false,rename:false,assumes:["reviewed direct private calls only, no reflective entry, subclass overrides or block self changes","stable prior contracts and normal Rails dispatch, no nonlocal exits bypassing tails"]}))
p changes.keys
