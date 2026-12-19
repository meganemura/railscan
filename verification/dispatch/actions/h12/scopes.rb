require "json"
require "digest"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
report="#{out}/pred2.json"
rows=[]
all="::ActiveRecord::Scoping::Named::ClassMethods#all"
merge="::ActiveRecord::SpawnMethods#merge"
JSON.parse(File.read(report))["files"].each do |f|
  Array(f["calls"]).each do |c|
    next unless c["kind"]=="typed" && c["return_type"]=="untyped"
    decl=c["method_decls"]
    next unless decl==[all] || decl==[merge]
    receiver=c["receiver_type"]=="self" ? c["self_type"] : c["receiver_type"]
    if decl==[all]
      model=receiver[/\Asingleton\(::(\w+)\)\z/,1]
      next unless model && c["arguments"].empty?
      needs=%W[standard_all stable_#{model} current_scope_#{model} default_scope_#{model} class_self]
    else
      model=receiver[/\A::(\w+)::ActiveRecord_Relation\z/,1]
      next unless model && c["arguments"].one? && c["arguments"].first["type"].match?(/\A::\w+::ActiveRecord_Relation\z/)
      needs=%W[standard_merge spawn_same_model relation_rhs ordinary_merger standard_all current_scope_#{model} default_scope_#{model} stable_#{model}]
    end
    path=f["path"]
    rows<<{path:,pin:Digest::SHA256.file("#{out}/#{path}").hexdigest,decl:,receiver:,model:,needs:,active:(needs & held).empty?,site:c["start"],arguments:c["arguments"],verified:false}
  end
end
classes=rows.select{|r|r[:decl]==[all]}.group_by{|r|r[:model]}
raise unless classes.size==7 && rows.size==34
classes.each do |model,sites|
  name=model.gsub(/([a-z])([A-Z])/,'\1_\2').downcase
  sig=File.read("tmp/pre-scope/#{name}.rbs")
  raise unless sig.include?("class ::#{model}::ActiveRecord_Relation < ::ActiveRecord::Relation")
  if ENV["SYNTHETIC_ALL"]=="1" && sites.all?{|r|r[:active]}
    raise unless sig.sub!(/^class ::#{model} < ::ApplicationRecord$/){|line|line+"\n  def self.all: (?all_queries: untyped) -> ::#{model}::ActiveRecord_Relation"}
  end
  File.write("#{out}/sig/sigfactory/#{name}.rbs",sig)
end
sig=File.read("tmp/pre-scope/spawn_methods.rbs")
if ENV["SYNTHETIC_MERGE"]=="1" && rows.select{|r|r[:decl]==[merge]}.all?{|r|r[:active]}
  raise unless sig.sub!("  def merge: ","  def merge: (::ActiveRecord::Relation) -> self | ")
end
File.write("#{out}/sig/sigfactory/active_record/spawn_methods.rbs",sig)
File.write("#{out}/scope-flow.json",JSON.pretty_generate({held:,rows:}))
require "prism"
file="app/controllers/moderations_controller.rb"
src=File.read("#{out}/#{file}")
call=Prism.parse(src).value.breadth_first_search{|n|Prism::CallNode===n && n.name==:eager_load && n.receiver&.slice=="Moderation.all"}
args=call.arguments.arguments
raise unless args.map(&:slice)==%w[:moderator :story]+["{comment: [:story, :user]}"]+%w[:tag :user :domain :origin :category]
deps=%w[ordinary_eager_load nested_hash]
pins={}
{"moderation"=>%w[moderator story comment tag user domain origin category],"comment"=>%w[story user]}.each do |owner,keys|
  model=File.read("#{out}/app/models/#{owner}.rb")
  pins[owner]=Digest::SHA256.hexdigest(model)
  keys.each do |key|
    raise unless model.lines.any?{|l|l.match?(/^  belongs_to :#{key}(?:,|$)/)}
    deps<<"#{owner}.#{key}"
  end
end
sig=File.read("#{out}/sig/sigfactory/moderation.rbs")
type="("+args.map{|n|Prism::SymbolNode===n ? n.slice : "{ comment: [:story, :user] }"}.join(", ")+") -> ::Moderation::ActiveRecord_Relation"
active=(deps & held).empty?
if active
  raise unless sig.sub!("  def eager_load: ","  def eager_load: "+type+" | ")
end
File.write("#{out}/sig/sigfactory/moderation.rbs",sig)
File.write("#{out}/nested-eager.json",JSON.pretty_generate({file:,pins:,deps:,held:,type:,active:,verified:false}))
