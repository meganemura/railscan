require_relative "finder259"
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
data=JSON.parse(File.read("tmp/pathkeys.json"))
abort unless data["sha"]==Digest::SHA256.file("tmp/ix136/config/routes.rb").hexdigest && data["sha"]=="da7be26acc34560cfaa7b6d25092b67731d0ab26be22e0be0616df076b9b441a"
held=ENV.fetch("HOLD","").split(",")
rows=[]
%w[comments stories suggestions mod/stories].each do |slug|
  path="app/controllers/#{slug}_controller.rb"
  src=sources.fetch(path)
  abort unless src==File.read("tmp/ix136/#{path}")
  host=src[/^class (\S+)/,1]
  model=slug=="comments" ? "Comment" : "Story"
  actions={}
  cls=Prism.parse(src).value.statements.body.grep(Prism::ClassNode).first
  cls.body.body.grep(Prism::DefNode).each do |d|
    d.breadth_first_search do |n|
      if Prism::CallNode===n && !n.receiver && n.name.to_s=="find_#{model.downcase}"
        (actions[d.name.to_s]||=[])<<n.location.start_line
      end
      false
    end
  end
  routes=data["routes"].select{|r|r.first==slug}
  if src.include?("before_action :find_story!")
    list=slug=="suggestions" ? %w[new create] : routes.map{|r|r[1]}.uniq
    list.each{|action|actions[action]=[4]}
  end
  actions.each do |action,lines|
    entries=routes.select{|r|r[1]==action}
    entries=[nil] if entries.empty?
    entries.each_with_index do |route,i|
      label="#{host}##{action}/#{i}"
      needs=%w[route_shape path_precedence standard_segments params_stable]+[label]
      scalar=route && route.last.include?("id") && !needs.intersect?(held)
      rows<<{host:,model:,action:,label:,lines:,route:,needs:,scalar:!!scalar}
    end
  end
end
out=rows.group_by{|r|r[:host]}.map do |host,group|
  paths=group.to_h{|r| [r[:label],r[:scalar] ? [r[:label]+"/scalar"] : []]}
  Finder259.bounds(host,group.first[:model],paths,held)
end
p rows.group_by{|r|r[:host]}.transform_values{|g|[g.size,g.count{|r|r[:scalar]},g.reject{|r|r[:scalar]}.map{|r|r[:action]}]}
p out.map{|r|r[:result]}
File.write("#{root}/route262.json",JSON.pretty_generate({pins:,routes_sha:data["sha"],rows:,out:,scope:"declared routes and direct calls or pinned callbacks only; synthetic constraints; no external entries"}))
