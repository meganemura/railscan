require_relative "selector_fold"

root,index,boot,proof=ARGV
plans=JSON.parse(File.read(proof)).fetch("plans")
comment,story=%w[Comment Story].map { |name| plans.fetch(plans.index { _1["key"]==["::"+name,false,"as_json"] }) }
raise unless comment["conditional_coverage"] && !story["conditional_coverage"] && !story["to"]
raise unless comment["paths"].map { _1["readers"].size }==[8,2]
path=comment["paths"].first["site"]["site"].first
model=JSON.parse(File.read(boot))["models"].find { _1["path"]==path }
src=File.read("#{root}/#{path}")
rows=JSON.parse(File.read(index))["rows"].select { _1["site"].first==path }
calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
# Fixed width mutations retain spans. Test rejection even with stale edges.
check=lambda do |s|
  tree=Prism.parse(s)
  raise unless tree.success?
  defs=tree.value.statements.body.grep(Prism::ClassNode).first.body.body.grep(Prism::DefNode)
  SelectorFold.analyze(defs.find { _1.name==:as_json },defs,calls,model)
end
raise unless check.call(src)[:to]==comment["to"]
[ [":score,",":other,"], ["send(k)","send(x)"], ["super&.html_safe","other&.html_safe"] ].each do |a,b|
  changed=src.gsub(a,b)
  raise a if changed==src || check.call(changed)&.dig(:to)
end

# A symbol supplied as the optional value extends the send set.
class SampleSerializer
  def extra_reader = 42
  def serialize(options)
    keys=[]
    keys.push(comments: options[:with_comments]) if options[:with_comments]
    keys.map { |k| k.values.first.is_a?(Symbol) ? send(k.values.first) : k.values.first }
  end
end
raise unless SampleSerializer.new.serialize(with_comments: :extra_reader)==[42]
puts "two selector groups, three rejections, external selector witness"
