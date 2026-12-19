require "json"
require "prism"
require "digest"
input,root,out=ARGV
data=JSON.parse(File.read(input))
targets=data["rows"].select{|r|r["status"]=="indirect"}
data["rows"].group_by{|r|r["path"]}.each do |file,sites|
  next unless file.end_with?("_controller.rb")
  src=File.read("#{root}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==data["pins"].fetch(file)
  owner=file.delete_prefix("app/controllers/").delete_suffix("_controller.rb")
  routes=data["routes"].select{|r|r.first==owner}
  next if routes.empty?
  tree=Prism.parse(src).value
  classes=tree.statements.body.grep(Prism::ClassNode)
  next unless classes.one?
  stmts=classes.first.body.body
  defs=stmts.grep(Prism::DefNode).reject(&:receiver)
  names=defs.map{|n|n.name.to_s}
  next unless names.uniq==names
  entries=Hash.new{|h,k|h[k]=[]}
  routes.each{|r|entries[r[1]]<<r}
  edges=[]
  stmts.grep(Prism::CallNode).each do |n|
    next unless n.name.to_s.match?(/\A(?:prepend_|append_)?(?:before|around|after)_action\z/)
    args=n.arguments&.arguments || []
    opts=args.grep(Prism::KeywordHashNode).flat_map(&:elements)
    only=opts.find{|a|Prism::AssocNode===a && a.key.slice=="only:"}&.value
    list=Prism::ArrayNode===only ? only.elements : [only]
    allowed=list.map(&:unescaped) if list.all?{|v|Prism::SymbolNode===v}
    args.grep(Prism::SymbolNode).each do |target|
      routes.each do |_,action,*|
        next if allowed && !allowed.include?(action)
        edges<<[action,target.unescaped,n.name.to_s,n.location.start_line]
      end
    end
    allowed=nil
  end
  defs.each do |d|
    d.breadth_first_search do |n|
      if Prism::CallNode===n && (!n.receiver || Prism::SelfNode===n.receiver) && names.include?(n.name.to_s)
        edges<<[d.name.to_s,n.name.to_s,"self",n.location.start_line]
      end
      false
    end
  end
  loop do
    changed=false
    edges.each do |from,to,*|
      merged=entries[to]|entries[from]
      next if merged==entries[to]
      changed=true
      entries[to]=merged
    end
    break unless changed
  end
  sites.each do |r|
    name,line=r["scope"]
    next unless defs.any?{|d|d.name.to_s==name && d.location.start_line==line}
    incoming=entries[name]
    next if incoming.empty?
    original=r["entries"]
    r["entries"]=incoming
    r["edges"]=edges.uniq
    r["deps"]=["entry_graph","graph:#{owner}","closed_callbacks","no_unlisted_sends"] if targets.include?(r) || incoming.sort_by(&:to_s)!=original.sort_by(&:to_s)
    r["status"]=incoming.all?{|e|e.last.include?(r["key"])} ? "required" : "not_universal"
  end
end
p targets.map{|r|r["status"]}.tally
p targets.select{|r|r["status"]=="required"}.map{|r|r["scope"].first}.tally
File.write(out,JSON.pretty_generate(data))
