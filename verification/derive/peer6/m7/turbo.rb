require_relative "mint_replay"
root,src,prior,out=ARGV
facts=JSON.parse(pin(src,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
slots=pin(prior,"3ac63283126dac538fd2fcd92cb77817c61af056f750ccdc3d93c2fd60c7e5c1").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
templates=facts.fetch("templates").to_h{|t|[t.fetch("path"),t]}
raise unless templates.size==100
edges=[]
calls=[]
templates.each do |path,t|
  code=t.fetch("code")
  if !code
    raise if File.read("#{root}/#{path}").match?(/leaf_(item|nav)_tag|leaves\/(edit|header|leaf)/)
    next
  end
  ast=Prism.parse("def compiled_view\n#{code}\nend")
  raise unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n
    if %i[leaf_item_tag leaf_nav_tag].include?(n.name)
      raise unless !n.receiver && n.block && n.arguments.slice=="leaf"
      calls<<[path,n.name]
    elsif (!n.receiver && n.name==:render) || n.receiver&.slice=="turbo_stream"
      args=n.arguments&.slice.to_s
      next unless args.match?(/"leaves\/(edit|leaf|header)"/)
      dest=case args
      when 'partial: "leaves/leaf", collection: @leaves, as: :leaf','"leaves/leaf", leaf: @leaf' then "leaf"
      when '"leaves/header", book: @book, leaf: @leaf' then "header"
      when ':dragged_item, partial: "leaves/edit", locals: { leaf: @leaf }',':leaves, partial: "leaves/edit", locals: { leaf: @leaf }' then "edit"
      else raise args
      end
      raise unless t["owners"].one? && facts["views"].any?{|v|v["owner"]==t["owners"].first && v["helpers"].include?("LeavesHelper")}
      child="app/views/leaves/_#{dest}.html.erb"
      edges<<[path,n.name,child,Array(templates.fetch(child)["rendered_by"]).include?(path),args]
    end
  end
end
raise unless edges.size==7 && edges.map{|e|e[1]}.tally=={render:5,replace:1,append:1}
raise unless edges.all?{|e|e[3]==(e[1]==:render)}
raise unless calls.sort==%w[edit header leaf].map{|n|["app/views/leaves/_#{n}.html.erb",n=="header" ? :leaf_nav_tag : :leaf_item_tag]}
raise unless edges.map{|e|e[2]}.uniq.sort==calls.map(&:first).sort
rules={429=>["::Leaf",[158,:stream,:updates,:collection,:closed]],430=>["::String",[:tag]],
       432=>["::Leaf",[:show,:closed]],433=>["::String",[:tag]]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,edges:edges,calls:calls,rules:rules,
  assumptions:["fixed view entry inventory including turbo and stable helpers","normal single creation, Leaf collection and active find callbacks","normal tag capture produces string; no supplied rest values"]}))
rules.each{|i,(ty,_)|raise unless slots[i-1].sub!(/\tuntyped\n$/,"\t#{ty}\n")}
File.write("#{out}/all.tsv",slots.join)
p slots.drop(1).group_by{|r|r.split("\t").take(3)}.values.map{|rs|rs.grep(/untyped/).size.then{|n|n==0 ? :full : n==rs.size ? :missing : :partial}}.tally
__END__
404200141c9b03a3eba821238d781894dc1aa0f810618d979cced0ea006468ec  app/helpers/leaves_helper.rb
cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba  app/controllers/books_controller.rb
613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6  app/controllers/leafables_controller.rb
2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6  app/controllers/concerns/set_book_leaf.rb
f151d037f57b769cc33463c2f73b2a1813f95a2d563954332a95b3f60da93a82  app/views/leaves/_edit.html.erb
3a45045ba9ce62aad2021b8bdad1e822ae36bc8132f800da982014d34ec43b5f  app/views/leaves/_header.html.erb
8044c8a8cec6d9be262540f7f222c83e4fe98e536056e406849294bfb8a2cca9  app/views/leaves/_leaf.html.erb
