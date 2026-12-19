require_relative "mint_replay"
root,prior,src,out=ARGV
base=pin(prior,"031ab14202afa71ba8bfd18bc6875b8e19353ab7f7ca0998a90dc26f1a7937f1").lines
facts=JSON.parse(pin(src,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
templates=facts.fetch("templates")
paths=Dir.glob("#{root}/app/views/**/*").select{|f|File.file?(f)}.map{|f|f.delete_prefix("#{root}/")}
raise unless templates.size==100 && paths.sort==(templates.map{|t|t["path"]}+["app/views/pwa/service-worker.js"]).sort
names=%i[house_toolbar house_toolbar_button house_toolbar_file_upload_button markdown_area leafable_edit_form]
calls=[]
templates.each do |t|
  path=t.fetch("path")
  raw=File.read("#{root}/#{path}")
  unless code=t["code"]
    raise if names.any?{|k|raw.include?(k.to_s)}
    next
  end
  tree=Prism.parse("def render_template\n"+code+"\nend")
  raise [path,tree.errors.map(&:message)].inspect unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && names.include?(n.name)
    raise path unless pins.key?(path) && t["owners"].one?
    helper=n.name==:leafable_edit_form ? "LeavesHelper" : "ActionText::TagHelper"
    owner=t["owners"].first
    raise unless facts["views"].any?{|v| v["owner"]==owner && v["helpers"].include?(helper)}
    args=n.arguments&.arguments.to_a.map(&:slice)
    raise unless n.receiver&.slice==(n.name==:markdown_area ? "form" : nil)
    raise unless !!n.block==(n.name!=:markdown_area)
    calls << [path,owner,n.name,args,n.location.start_offset-"def render_template\n".bytesize]
  end
end
get=->(name){calls.select{|r|r[2]==name}.map{|r|r[3]}.sort}
raise unless get.call(:house_toolbar)==[['id: "house_toolbar"']]
raise unless get.call(:house_toolbar_file_upload_button)==[[]]
raise unless get.call(:house_toolbar_button)==%w[bold italic quote code link bulletList numberList].map{|s|[s.inspect]}.sort
raise unless get.call(:markdown_area)==[[':body','toolbar: "house_toolbar", required: true, autofocus: true, class: "page__editor"']]
raise unless get.call(:leafable_edit_form)==%w[page picture section].map{|k|[k,'id: "leafable-editor"']}
txt="::String"
leaf="::Page | ::Section | ::Picture | nil"
rules={
  51=>[txt,[:views]],52=>[txt,[:tag]],53=>[txt,[:views]],55=>[txt,[:tag]],
  56=>[txt,[:views,:default]],58=>[txt,[:tag]],59=>[txt,[:views,:default]],
  60=>["::Symbol",[:views,:builder]],61=>["::String | bool",[:views,:builder]],
  62=>[leaf,[:views,:builder,:types]],63=>[txt,[:tag]],64=>["nil",[:views,:builder,:default]],
  73=>[leaf,[62,:closed]],74=>[txt,[:to_s]],
  434=>[txt,[:views]],435=>[leaf,[:views,:types]],436=>[txt,[:views,:form_with]]
}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,calls:calls,rules:rules,
  assumptions:["complete call inventory and stock helper inclusion, builder forwarding unchanged, no alternate dynamic entry",
   "Leafable TYPES exhaustive with nullable lookup, instance locals unchanged, standard form_with capture and normal tag/string contracts",
   "keyword rest denotes element; defaults only where all calls omit; test helper has separate owner"]}))
[nil,:views,:types,:builder,:tag].each do |cut|
  rows=base.map(&:dup)
  rules.each do |i,(ty,deps)|
    next if deps.include?(cut) || deps.grep(Integer).any?{|j|rows[j-1].include?("untyped")}
    raise unless rows[i-1].sub!(/\tuntyped\n$/,"\t#{ty}\n")
  end
  File.write("#{out}/#{cut||'all'}.tsv",rows.join)
  groups=rows.drop(1).group_by{|r|r.split("\t").take(3)}
  p [cut,943-rows.grep(/untyped/).size,groups.values.map{|rs|rs.grep(/untyped/).size.then{|n|n==0 ? :full : n==rs.size ? :missing : :partial}}.tally]
end
__END__
68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903  app/models/leafable.rb
404200141c9b03a3eba821238d781894dc1aa0f810618d979cced0ea006468ec  app/helpers/leaves_helper.rb
2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6  app/controllers/concerns/set_book_leaf.rb
613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6  app/controllers/leafables_controller.rb
0375ae1eafcae48f8b1aa76ebaa99a332fd8362c33639adcf499fc66b47c62d0  app/views/pages/_house_toolbar.html.erb
bd8f9cd94d5beac67d050820522e897d128fd5452d41e990e8f2e4c512a421a0  app/views/pages/_form.html.erb
2e8438160d19905b40a1de2ba269e4be5860fda319f370e957b0c0b8f3e32445  app/views/pages/edit.html.erb
ec03cdbfb6d2adfc48765a1d264fc790dac882568c0afb1b6432c9895e49addc  app/views/pictures/_form.html.erb
0e5bcfd89641fef467720be948bc30d04e8a932cd69516ac0693359b884c5438  app/views/pictures/new.html.erb
7f894f42b392609ce41d69da4f4474901933c8eb33b43a15e0e892d57b88a69d  app/views/pictures/edit.html.erb
42d00bf2dd44f1e850c6b9e66c2e7bbdd27acfbb9a36c63ae3eec54707ac1f4a  app/views/sections/_form.html.erb
1da59a75f6f7529eaf4d358b77bccac4730e96751817b78ce9ec7e48e9837a32  app/views/sections/new.html.erb
0440d62a143d91cc31d1f4834bc4aff8fb894977d224ff300f41a2387cf3c787  app/views/sections/edit.html.erb
9b839bbd4f288e7beb9232d1239cf555600a70b46f6238a6555df6f4b1d53f7b  lib/rails_ext/action_text_tag_helper.rb
