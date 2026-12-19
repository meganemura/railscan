require_relative "forward_catalog"
require "prism"
app,facts,base,attach,calls,core,out=ARGV
files=DATA.to_h{|line|sha,path=line.split;[path,pin("#{app}/#{path}",sha)]}
theme=files.fetch("app/models/book.rb")[/enum :theme, %w\[ ([a-z ]+) \]\.index_by\(&:itself\)/,1].split
raise unless theme.size==7 && theme.uniq==theme
template="app/views/books/_form.html.erb"
src=files.fetch(template)
raise unless src.include?("form_with model: book") && src.include?("Book.themes.keys.each do | theme |")
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
code=f["templates"].find{|t|t["path"]==template}.fetch("code")
def nodes(text)
  parsed=Prism.parse(text)
  raise unless parsed.success?
  all=[parsed.value]
  all.each{|n|all.concat(n.compact_child_nodes)}
  all
end
all=nodes("def render_template\n"+code+"\nend")
controls=all.grep(Prism::CallNode).select{|n|n.receiver&.slice=="form"}
raise unless controls.one?{|c|c.slice=='form.submit "Save", hidden: true'}
fields=controls.reject{|c|c.name==:submit}.map do |c|
  args=c.arguments.arguments
  raise if c.name==:check_box && !(args.size==2 && Prism::KeywordHashNode===args.last)
  raise [c.name,args.first.type].inspect unless Prism::SymbolNode===args.first
  [c.name,args.first.unescaped]
end
raise unless fields.sort==[[:radio_button,"theme"],[:file_field,"cover"],[:text_field,"title"],
  [:text_area,"subtitle"],[:text_field,"author"],[:check_box,"everyone_access"]].sort
raise unless all.grep(Prism::CallNode).any?{|n|n.slice=='check_box_tag "remove_cover", "true"'}
ctrl=files.fetch("app/controllers/books_controller.rb")
body=nodes(ctrl).grep(Prism::DefNode).find{|n|n.name==:book_params}.body
raise unless body.slice.start_with?("uploaded_files_only params.fetch(:book, {}).permit(") && body.slice.end_with?(", :cover")
allowed=body.body.first.arguments.arguments.first.arguments.arguments.map(&:unescaped)
raise unless allowed.sort==(fields.map(&:last)+["remove_cover"]).sort
raise unless files.fetch("app/controllers/concerns/uploaded_files.rb").include?("!uploaded_file?(value)")
contracts=JSON.parse(pin(attach,"98082bc4c96e1071a281cb9fcdb2e2ee3038d8db68a05f2d2004301b51fb91ec"))
attachment=contracts.take(4).find{|c|c["owner"]=="::Book" && c["name"]=="cover"}
boxes=JSON.parse(pin("#{base}/branches.json","2b88f52e6cf78de77c2f7a24fd758e99fd924668ffe722fd2c32d80674652aee")).take(6).select{|r|r["owner"]=="::Book" && r["name"]=="everyone_access="}
tests=JSON.parse(pin(calls,"eea7043bc1da66d638e1f741ac87272aa07269c29e2aefb8671b83e5f01257f0"))
site=tests.find{|r|r["site"]==["app/controllers/books_controller.rb",24,"new","Book"]}
raise unless ctrl.lines[23].include?("Book.new(book_params)")
b,map=builder(base)
getter=b.build_instance(map.fetch("::BooksController")).methods.fetch(:book_params)
param=getter.method_types.first.type.return_type.to_s
types=b.build_singleton(map.fetch("::Book")).methods.fetch(:new).method_types
matched=types.select{|m|m.type.required_positionals.one? && m.type.required_positionals.first.type.to_s==param}
raise unless matched.one?
rows=theme.map do |color|
  args=%w[title subtitle author].map{|key|{key:key,atom:"::String"}}+[{key:"theme",atom:color.inspect}]
  {form:site.merge("args"=>args),attachment:attachment,boxes:boxes,allowed:allowed,
   parameter:param,result:matched.first.type.return_type.to_s}
end
bad=rows.flat_map do |r|
  form=r[:form]
  [r.merge(boxes:[]),r.merge(attachment:attachment.merge("input"=>["::String"])),
   r.merge(form:form.merge("args"=>form["args"]+[{key:"remove_cover",atom:"::String"}])),
   r.merge(allowed:allowed-["cover"]),r.merge(result:"::Book")]
end
Dir.mkdir(out)
file="#{out}/rows.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/BookForm.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*7+[false]*35
p [rows.size,bad.size]
__END__
d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329 app/models/book.rb
cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba app/controllers/books_controller.rb
6cc3e8e5fb45ef90b4093a7c40d156e84353a6d529d6fba55918d1c0c38ff838 app/controllers/concerns/uploaded_files.rb
a26b8c1e40b64b8bb5087e21be8f662fc0e7766853bfbd78992350143369e596 app/views/books/_form.html.erb
