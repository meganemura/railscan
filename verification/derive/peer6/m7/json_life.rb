require_relative "forward_catalog"
app,r,base,out=ARGV
ledger=JSON.parse(pin("#{r}/factory/ledger.json","ee369ca71024775a8e4d942f5851654a852b537751b4fade819fae92d0dd4f7e"))
src=pin("#{app}/app/models/oauth/error.rb",ledger.fetch("sha"))
pin("#{base}/sig/oauth/error.rbs","51a735808feddfed76069e54d0ac1cfe0e49e87b7f7989d73baef2ebc5a8d005")
sites={}
ledger.fetch("sites").each do |id,entries|
  raise unless entries.one?
  sha,left,right,op,index=entries.first.split(":")
  raise unless sha==ledger.fetch("sha") && op=="new" && index=="0"
  text=src.byteslice(Integer(left)...Integer(right))
  code=text[/\Anew :(\w+), description \|\| "/,1]
  raise text unless code && !sites.key?(code)
  sites[code]=Integer(id)
end
raise unless sites.size==13
calls=[]
files={}
Dir.glob("#{app}/app/**/*.rb").sort.each do |p|
  data=File.binread(p)
  path=p.delete_prefix(app+"/")
  files[path]=Digest::SHA256.hexdigest(data)
  ast=Prism.parse(data)
  raise p unless ast.success?
  todo=[ast.value]
  todo.each do |x|
    todo.concat(x.compact_child_nodes)
    next unless Prism::CallNode===x && x.receiver&.slice=="Oauth::Error"
    args=x.arguments&.arguments||[]
    raise if x.block || args.size>1
    mode=case arg=args.first
    when nil then "default"
    when Prism::StringNode,Prism::InterpolatedStringNode then "text"
    else
      raise unless arg.slice=="invalid.record.errors.full_messages.to_sentence"
      "sentence"
    end
    calls<<[sites.fetch(x.name.to_s),mode,path,files[path],x.location.start_line,x.slice]
  end
end
raise unless calls.sort==ledger.fetch("calls").sort && calls.map(&:first).uniq.sort==sites.values.sort
body=Prism.parse(src).value.statements.body.first.body
init=body.body.grep(Prism::DefNode).find{|x|x.name==:initialize}
raise unless init.parameters.slice=="code, description = nil" &&
  init.body.body.map(&:slice)==["@code = code.to_sym","@description = description","super(description || code.to_s)"]
writes=[body]
writes.each{|x|writes.concat(x.compact_child_nodes)}
raise unless writes.select{|x|x.type.to_s.match?(/instance_variable.*write/)}==init.body.body.take(2)
b,n=builder(base)
owner=n.fetch("::Oauth::Error")
ms=b.build_instance(owner).methods
raise unless ms.fetch(:as_json).method_types.first.type.return_type.to_s=="{ error: ::String, ?error_description: ::String }"
raise unless ms.fetch(:initialize).method_types.first.type.optional_positionals.one?
cs=b.build_singleton(owner).methods
sites.each_key do |code|
  ts=cs.fetch(code.to_sym).method_types
  raise unless ts.one? && ts.first.type.return_type.to_s=="::Oauth::Error" &&
    ts.first.type.optional_positionals.map{|a|a.type.to_s}==["::String?"]
end
Dir.mkdir(out)
{"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
 "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef",
 "Terminal"=>"f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5"}.each do |name,h|
  File.write("#{out}/#{name}.lean",pin("#{r}/rev4/#{name}.lean",h))
end
text=File.readlines("#{__dir__}/Correlated.lean").grep(/^def IsText /)
raise unless text.one?
File.write("#{out}/ScopeCore.lean","import Terminal\nopen Body\nnamespace Correlated\n"+text.first+"end Correlated\n")
%w[RestFrame JsonFrame Factory JsonLife JsonInit].each{|f|FileUtils.cp("#{__dir__}/#{f}.lean",out)}
Dir.chdir(out) do
  %w[SourceExits Body Terminal ScopeCore RestFrame JsonFrame Factory JsonLife JsonInit].each do |f|
    log,ok=Open3.capture2e({"LEAN_PATH"=>Dir.pwd},"lean","-o","#{f}.olean","#{f}.lean")
    raise log unless ok.success? && !log.include?("sorryAx")
    puts log if f=="JsonLife" || f=="JsonInit"
  end
  File.write("calls.json",JSON.generate({sites:sites,calls:calls.sort,files:files,requires:ledger.fetch("requires")}))
  p [files.size,sites.size,calls.map{|c|c[1]}.tally]
end
