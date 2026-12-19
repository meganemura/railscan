require_relative "forward_catalog"
app,rails,src,facts,base,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
raise unless f["sigfactory"]==67
pin("#{base}/certificate.json","fd35469aa8f2288c8de359d608af4d2543a5bc7375ace425187f40037bacb585")
ar="#{src}/activerecord/lib/active_record"
pin("#{ar}/associations/builder/singular_association.rb","e63b06d9837d24d5543abfa2e7ead3c7c54197383e8de54d8c296c2b46492b7c")
pin("#{ar}/delegated_type.rb","3796e35b50925420ca69d53ceaf497535902d4b1b968b95d29ac3de448267c89")
sources={}
DATA.each_line do |line|
  owner,role,kind,sha,path=line.split
  file="#{path.start_with?("activestorage/") ? rails : app}/#{path}"
  text=pin(file,sha)
  pattern=kind=="poly" ? "belongs_to :record, polymorphic: true" : "delegated_type :leafable, types: Leafable::TYPES"
  raise unless text.include?(pattern)
  sources[[owner,role]]=kind
end
def inspect_tree(root,f,sources)
  b,map=builder(root)
  f["models"].flat_map do |m|
    owner=m["name"]
    m["associations"].reject{|a|a["collection"]}.flat_map do |a|
      name=a["name"]
      kind=sources[[owner,name]]
      raise unless %w[belongs_to has_one].include?(a["macro"]) && !a.key?("polymorphic")
      raise if kind && a["macro"]!="belongs_to"
      d=b.build_instance(map.fetch("::"+owner))
      {"build"=>"build_#{name}","create"=>"create_#{name}","bang"=>"create_#{name}!"}.map do |method,label|
        hit=d.methods[label.to_sym]
        raise label if hit && hit.accessibility!=:public
        {owner:owner,role:name,method:method,label:label,source:kind||"unknown",
         present:!!hit,origin:hit&.defined_in&.to_s,types:hit&.method_types&.map(&:to_s)}
      end
    end
  end
end
before=inspect_tree(base,f,sources)
raise unless before.size==117 && before.map{|r|r.values_at(:owner,:label)}.uniq.size==117
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
before.select{|r|r[:source]=="poly"}.each do |r|
  path={"ActionText::Markdown"=>"action_text/markdown","ActiveStorage::Attachment"=>"active_storage/attachment"}.fetch(r[:owner])
  file="#{out}/sig/#{path}.rbs"
  str=File.read(file)
  line="  def #{r[:label]}: (?untyped attributes) ?{ (untyped) -> void } -> untyped\n"
  raise unless str.scan(line).one? && str.sub!(line,"")
  File.write(file,str)
end
after=inspect_tree(out,f,sources)
raise unless before.zip(after).all?{|u,v|u[:source]=="poly" ? u[:present] && !v[:present] : u==v}
profile=after.map{|r|r[:source]=="unknown" ? r.merge(source:"plain",assumption:"nonpolymorphic") : r}
cuts=profile.map{|r|r.merge(source:"unknown")}+profile.map{|r|r.merge(present:!r[:present])}
file="#{out}/sets.json"
File.write(file,JSON.generate(before+after+profile+cuts))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ConstructorSet.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
scores=JSON.parse(log.lines.last).each_slice(117).map{|xs|xs.count(true)}
p scores
raise unless scores==[6,12,117,0,0]
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
__END__
ActionText::Markdown record poly e788e56970549cd7c45349e1c87cdccb95ca7459f07dc99ba13157ed13060293 lib/rails_ext/action_text_markdown.rb
ActiveStorage::Attachment record poly b7b936d55f2837b2bb396d336bb436663befffa523b409a4b29d9bb5f1cd701c activestorage/app/models/active_storage/attachment.rb
Leaf leafable delegated 6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca app/models/leaf.rb
Edit leafable delegated 82d26a0e4fb2ebe256a8bde52595c42e2f8ab4de46fc0a052c514a0e7bc252b0 app/models/edit.rb
