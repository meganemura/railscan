require "prism"
require_relative "bounded_writer"
dir=ARGV.fetch(0)
app="verification/targets/lobsters"
fields=JSON.load_file("#{dir}/fields.json")
inventory=JSON.parse(pin("#{dir}/lobsters.json","e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"))
writers=[]
caches=[]
inventory.each do |path,sha,_|
  source=pin("#{app}/#{path}",sha)
  tree=Prism.parse(source)
  raise path unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless c.body
    owner="::#{c.constant_path.slice}"
    c.body.body.each do |n|
      if Prism::CallNode===n && n.name==:attr_writer && !n.receiver
        n.arguments.arguments.each{|sym|writers<<[owner,sym.unescaped]}
      elsif Prism::DefNode===n && n.name==:filtered_count && !n.receiver
        caches<<[owner,n.slice]
      end
    end
  end
end
raise writers.inspect unless writers.sort==[["::Story","fetched_response"],["::Tag","filtered_count"]]
raise unless caches==[["::Tag","def filtered_count\n    @filtered_count ||= TagFilter.where(tag_id: id).count\n  end"]]
base=pin("#{dir}/bounded.rbs","e338aba93d63b8b435d266d8fd608329f340ef4516e8c7a6b3662ecede0d9753")
rows=JSON.parse(pin("#{dir}/bounded.json","b789c895c2f9c4d47476981e4a809b33313bb571345b254ca3af744b7aa59e41")).fetch("rows")
free=fields.select{|f|f["macro"]=="attr_accessor"}.map{|f|f.values_at("owner","name")}-rows.map{|f|f.values_at("owner","name")}
raise unless free==[["::HatRequest","rejection_comment"],["::Story","latest_comment_id"],["::Tag","stories_count"]]
text=base+free.map{|o,n|"class #{o}\n  def #{n}=: [X] (X) -> X\nend\n"}.join
text+="class ::Tag\n  def filtered_count=: [X < (::Integer | nil | false)] (X) -> X\n  def filtered_count: () -> ::Integer\nend\n"
file="#{dir}/frame.rbs"
File.write(file,text)
all=index(File.read(file))
raise unless all.size==91 && all.map(&:first).uniq.size==91
extra=all.drop(86).map{|k,t|raise unless t.one?; [k,t.first.to_s]}
raise unless extra.last(2)==[[["::Tag","filtered_count="],"[X < ::Integer | nil | false] (X) -> X"],[["::Tag","filtered_count"],"() -> ::Integer"]]
actual=extra.take(3).map{|(owner,n),ty|raise unless n.end_with?("=");{owner:,name:n.delete_suffix("="),ty:}}
raise unless actual.map{|f|f.values_at(:owner,:name)}==free
File.write("#{dir}/frame.json",JSON.generate({readers:rows,free:actual}))
