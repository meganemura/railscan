require_relative "forward_catalog"
app,r,life,base,out=ARGV
pins=DATA.readlines.to_h{|s|h,p=s.split;[p,h]}
pins.each{|p,h|pin("#{app}/#{p}",h)}
f=JSON.parse(pin("#{r}/wbfacts.json","b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
routes=f["routes"].select{|x|x["controller"]=="::PagesController"}.map{|x|x["action"]}
raise unless %w[new edit].all?{|x|routes.include?(x)}
b,n=builder(base)
leaf=b.build_instance(n.fetch("::Leaf")).methods.fetch(:leafable)
raise unless leaf.method_types.one?
ty=leaf.method_types.first.type.return_type
raise unless RBS::Types::Optional===ty && RBS::Types::Union===ty.type
types=ty.type.types.map{|t|t.name.to_s.delete_prefix("::")}
raise unless types==%w[Page Section Picture]
known=types.flat_map do |name|
  models=f.fetch("models").select{|m|m["name"]==name}
  raise unless models.one?
  models.first.fetch("associations").filter_map do |a|
    next unless a["model"]=="ActionText::Markdown" && a["name"].start_with?("markdown_")
    [name,a["name"].delete_prefix("markdown_")]
  end
end
raise unless known==[["Page","body"]]
Dir.mkdir(out)
%w[RoleState ForwardKeys].each{|x|FileUtils.cp("#{__dir__}/#{x}.lean",out)}
proof=File.read("#{__dir__}/MarkdownPath.lean")
table=known.map{|c,a|"(#{c.to_json},#{a.to_json})"}.join(",")
proof<< <<~LEAN
  open MarkdownPath
  def ts := #{types.to_json}
  def table := [#{table}]
  theorem pageOnly {k kw toolbar css required focus content}
      (e : Entry ts k)
      (args : List.Perm kw (ForwardKeys.form toolbar css required focus))
      (miss : ¬ content Body.V.null)
      (reach : Prefix table k "body" content (Body.read kw "value")) :
      k = "Page" := by
    have hit := filtered e args miss reach
    have eq : eligible ts table = ["Page"] := by decide
    simpa [eq] using hit
  #print axioms pageOnly
LEAN
File.write("#{out}/Check.lean",proof)
deps=File.expand_path(life)
Dir.chdir(out) do
  %w[RoleState ForwardKeys Check].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>Dir.pwd+":"+deps},"lean","-o","#{name}.olean","#{name}.lean")
    raise log unless ok.success? && !log.include?("sorryAx")
    puts log if name=="Check"
  end
end
FileUtils.cp_r("#{base}/sig",out)
keys="toolbar: ::String, required: bool, autofocus: bool, class: ::String"
forms={markdown_area:"(::Page | ::Section | ::Picture record, :body name, #{keys}) -> ::String",
  uploads_signed_id_for:"(::Page record) -> ::String"}
builder_sig="(:body method, #{keys}) -> ::String"
before,after=JSON.parse(pin("#{base}/certificate.json","350d3e7e6327a9a9421c21df30779a16d5c599338c299d148b89ec5640fdc06e"))
raise unless before==after
edits={}
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |file|
  s=File.read(file)
  next unless s.include?("def markdown_area:") || s.include?("def uploads_signed_id_for:")
  changes=[]
  RBS::Parser.parse_signature(s).last.each do |decl|
    owner=decl.name.to_s
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless forms.key?(m.name)
      raise if edits.key?([owner,m.name]) || !m.overloads.one?
      t=owner=="::ActionView::Helpers::FormBuilder" ? builder_sig : forms.fetch(m.name)
      edits[[owner,m.name]]=t
      changes<<[m.location.source,"def #{m.name}: #{t}"]
    end
  end
  changes.each{|old,new_text|raise unless s.scan(old).one?;s.sub!(old,new_text)}
  File.write(file,s)
end
raise edits.size.to_s unless edits.size==33
b,n=builder(out)
edits.each do |(owner,name),t|
  if owner.end_with?("::_View")
    k=b.env.interface_decls.keys.find{|x|x.to_s==owner}
    ms=b.build_interface(k).methods
  else
    ms=b.build_instance(n.fetch(owner)).methods
  end
  m=ms.fetch(name)
  raise [owner,t,m.method_types.map(&:to_s)].inspect unless m.defined_in.to_s==owner && m.method_types.map(&:to_s)==[t]
  next unless owner=="::ActionText::TagHelper"
  [before,after].each_with_index do |a,i|
    rows=a.select{|e|JSON.parse(e.fetch("key")).drop(1)==[owner,"false",name.to_s]}
    raise unless rows.one?
    rows.first["branches"]=i.zero? ? [t] : m.method_types.map(&:to_s)
  end
end
File.write("#{out}/certificate.json",JSON.generate([before,after]))
File.write("#{out}/path.json",JSON.generate({types:types,known:known,scope:"pages/form only",files:pins,keys:edits.keys}))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
__END__
613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6  app/controllers/leafables_controller.rb
e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2  app/controllers/pages_controller.rb
2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6  app/controllers/concerns/set_book_leaf.rb
404200141c9b03a3eba821238d781894dc1aa0f810618d979cced0ea006468ec  app/helpers/leaves_helper.rb
bd8f9cd94d5beac67d050820522e897d128fd5452d41e990e8f2e4c512a421a0  app/views/pages/_form.html.erb
e7b4847a694e00dcc2f04e865dddeeec70c827b3e3bc4f369229b3ab5b11072b  app/views/pages/new.html.erb
2e8438160d19905b40a1de2ba269e4be5860fda319f370e957b0c0b8f3e32445  app/views/pages/edit.html.erb
9b839bbd4f288e7beb9232d1239cf555600a70b46f6238a6555df6f4b1d53f7b  lib/rails_ext/action_text_tag_helper.rb
98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc  lib/rails_ext/action_text_has_markdown.rb
4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde  app/models/page.rb
