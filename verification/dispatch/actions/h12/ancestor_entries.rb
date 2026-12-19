require "json"
require "digest"
require "prism"
input,root,out=ARGV
data=JSON.parse(File.read(input))
units={}
data["pins"].each do |file,h|
  next unless file.start_with?("app/controllers/")
  src=File.read("#{root}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==h
  Prism.parse(src).value.statements.body.each do |n|
    next unless Prism::ClassNode===n || Prism::ModuleNode===n
    name=n.constant_path.slice
    raise name if units.key?(name)
    next unless n.body
    stmts=n.body.body
    mix=stmts.grep(Prism::CallNode).select{|m|m.name==:include}.flat_map{|m|m.arguments.arguments.map(&:slice)}
    parent=n.superclass&.slice if Prism::ClassNode===n
    units[name]=[file,stmts,mix+[parent].compact]
  end
end
targets=data["rows"].select{|r|r["status"]=="indirect"}
targets.each{|r|r["hosts"]=[]}
units.each do |name,(file,*)|
  next unless file.end_with?("_controller.rb")
  controller=file.delete_prefix("app/controllers/").delete_suffix("_controller.rb")
  routes=data["routes"].select{|r|r.first==controller}
  next if routes.empty?
  chain=[]
  visit=lambda do |key|
    next if chain.include?(key) || !units[key]
    chain<<key
    units[key].last.each{|a|visit.call(a)}
  end
  visit.call(name)
  next unless targets.any?{|r|chain.any?{|k|units[k].first==r["path"]}}
  edges=[]
  chain.each do |owner|
    units[owner][1].each do |n|
      if Prism::DefNode===n && !n.receiver
        n.breadth_first_search do |c|
          if Prism::CallNode===c && (!c.receiver || Prism::SelfNode===c.receiver)
            edges<<[n.name.to_s,c.name.to_s,owner,c.location.start_line]
          end
          false
        end
      elsif Prism::CallNode===n && n.name.to_s.match?(/(?:before|after|around)_action$/)
        args=n.arguments&.arguments||[]
        only=args.grep(Prism::KeywordHashNode).flat_map(&:elements).find{|a|Prism::AssocNode===a && a.key.slice=="only:"}&.value
        args.grep(Prism::SymbolNode).each do |sym|
          routes.each do |_,act,*|
            next if Prism::ArrayNode===only && only.elements.all?{|x|Prism::SymbolNode===x} && !only.elements.map(&:unescaped).include?(act)
            edges<<[act,sym.unescaped,owner,n.location.start_line]
          end
        end
      end
    end
  end
  targets.each do |r|
    next unless chain.any?{|k|units[k].first==r["path"]}
    names=[r["scope"].first]
    loop do
      before=names.size
      names|=edges.filter_map{|a,b,*|a if names.include?(b)}
      break if before==names.size
    end
    incoming=routes.select{|e|names.include?(e[1])}
    r["hosts"]<<{name:,chain:,incoming:,edges:edges.select{|a,b,*|names.include?(b)}}
  end
end
targets.each do |r|
  entries=r["hosts"].flat_map{|h|h[:incoming]}
  p [r["scope"].first,r["key"],entries.size,entries.count{|e|e.last.include?(r["key"])}]
end
File.write(out,JSON.pretty_generate(data))
