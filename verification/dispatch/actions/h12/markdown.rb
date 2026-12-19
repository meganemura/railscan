require "digest"
require "prism"
require "json"
require "rbs"
root,archive,out=ARGV
lib="extras/markdowner.rb"
pin=Digest::SHA256.file("#{archive}/#{lib}").hexdigest
raise unless pin=="b9c63bcdd347598fe8f62fc3513a4c0a9dbdaa5d73e6c70514e76c5bf5a4e252"
deps=%w[archive_matches_boot stable_lookup standard_html_safe string_inner_html no_nonlocal_exits]
hold=ENV["HOLD"]
rows=[]
apply=lambda do |model,name,source,line,parent,needs|
  file="sig/sigfactory/#{model}.rbs"
  base=File.readlines("#{root}/#{file}").select{|l|l.include?(" def #{name}:") && l.end_with?(" -> untyped\n")}
  raise [model,name].inspect unless base.one?
  sig=File.read("#{out}/#{file}")
  old=base.first
  new_sig=old.delete_suffix("untyped\n")+"::String\n"
  raise unless [old,new_sig].one?{|v|sig.scan(v).one?}
  active=!needs.include?(hold)
  sig=sig.sub(new_sig,old)
  sig=sig.sub(old,new_sig) if active
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}.new",sig)
  File.rename("#{out}/#{file}.new","#{out}/#{file}")
  rows<<{model:,name:,source:,line:,parent:,needs:,active:}
end
apply.call("markdowner","self.to_html",pin,nil,["blank","body","no_body"],deps)
Dir["#{root}/app/models/*.rb"].sort.each do |file|
  src=File.read(file)
  next unless src.include?("Markdowner.to_html")
  path=file.delete_prefix(root+"/")
  raise unless File.read("#{archive}/#{path}")==src
  model=File.basename(file,".rb")
  source=Digest::SHA256.hexdigest(src)
  ast=Prism.parse(src)
  raise unless ast.success?
  methods=ast.value.statements.body.first.body.body.grep(Prism::DefNode)
  methods.each do |m|
    next unless m.body.is_a?(Prism::StatementsNode) && m.body.body.one?
    call=m.body.body.first
    next unless Prism::CallNode===call && call.name==:to_html && call.receiver&.slice=="Markdowner" && !call.block
    needs=deps+[model]
    apply.call(model,m.name,source,call.location.start_line,"Markdowner.to_html",needs)
    methods.each do |setter|
      next unless setter.name.to_s.end_with?("=") && setter.body.is_a?(Prism::StatementsNode)
      tail=setter.body.body.last
      next unless Prism::CallNode===tail && tail.attribute_write? && tail.arguments.arguments.last.slice==m.name.to_s
      next if setter.breadth_first_search{|n|Prism::ReturnNode===n}
      apply.call(model,setter.name,source,tail.location.start_line,m.name,needs+["implicit_self","assignment_rhs"])
    end
  end
end
p rows.map{|r|r[:name]}
File.write("#{out}/markdown-proof.json",JSON.pretty_generate({rows:,hold:,verified:false}))
