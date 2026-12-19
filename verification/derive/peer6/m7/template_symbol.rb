require_relative "forward_catalog"
require "prism"
app,boot,plan,source,inventory,out = ARGV
ts = JSON.parse(pin(boot,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["templates"]
hosts = JSON.parse(pin(plan,"a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1"))["hosts"]
f = JSON.parse(pin(source,"d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685"))
pin(inventory,"480c157ab6a65a830b2c481b6ca7207baedef1bb595b7d68d6be7872a2b20a48")
src = pin("#{app}/app/helpers/translations_helper.rb","b8695823cf1f6acded0eb873b178e41594a2241a5f557ed63c56fd9865f90f93")
root = Prism.parse(src)
raise unless root.success?
table,inner,outer = root.value.statements.body.first.body.body
raise unless table.name==:TRANSLATIONS && inner.name==:translations_for && outer.name==:translation_button
keys = table.value.elements.map{|kv|kv.key.unescaped}.sort
raise unless keys.uniq.size==19 && keys.size==19
def calls(n,name)
  nodes = [n]
  nodes.each{|x|nodes.concat(x.compact_child_nodes)}
  nodes.grep(Prism::CallNode).select{|x|!x.receiver && x.name==name}
end
forward = calls(outer,:translations_for)
raise unless forward.one? && forward.first.arguments.slice=="translation_key" &&
  inner.slice.include?("TRANSLATIONS[translation_key]")
sites = []
positions = []
ts.each do |t|
  next unless t["code"]
  tree = Prism.parse("def render_template\n"+t["code"]+"\nend")
  raise unless tree.success?
  calls(tree.value,:translation_button).each do |call|
    args = call.arguments.arguments
    raise unless args.one? && Prism::SymbolNode===args.first && !call.block
    ids = t.fetch("owners").map{|h|hosts.index(h) or raise}
    path = %w[translation_button translations_for].map do |name|
      id = f["origins"].index{|o|o["owner"]=="TranslationsHelper" && o["name"]==name}
      idx = f["rows"].index do |r|
        q = r["proj"]["query"]
        q && q["methodId"]==id && (ids-q["hosts"]).empty?
      end
      raise unless idx
      {idx:,methodId:id}
    end
    sites << {hosts:ids,arg:args.first.unescaped,path:}
    positions << [t.fetch("path"),call.location.start_line-1]
  end
end
raise unless sites.size==26 && sites.map{|s|s[:arg]}.uniq.sort==keys
Dir.mkdir(out)
File.write("#{out}/positions.json",JSON.generate(positions))
bad = sites.flat_map do |s|
  [s.merge(arg:"missing"),s.merge(hosts:[]),s.merge(hosts:[99]),s.merge(path:[]),s.merge(path:s[:path].take(1)),s.merge(path:s[:path].reverse),
   s.merge(path:[s[:path].first,s[:path].last.merge(methodId:99)])]
end
file = "#{out}/sites.json"
File.write(file,JSON.generate([keys,sites+bad]))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/TemplateSymbol.lean",source,inventory,file)
raise log[0,400] unless ok.success? && JSON.parse(log.lines.last)==[true]*26+[false]*182
p [sites.size,positions.map(&:first).uniq.size,keys.size,bad.size]
