require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"demo_content"=>"e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756",
      "concerns/positionable"=>"03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a"}
pins.each{|f,h|pin("#{app}/app/models/#{f}.rb",h)}
a=JSON.parse(pin("#{prior}/decoded.json","4a10801a5e14a7cba8b6a8cfc3427f58c5b429243b5b0c1b7c4cbbe0d86e60ba"))
e,d=JSON.parse(pin("#{prior}/certificate.json","3caf0a0fff08810ef17e5e3816dda05d4bee6ced68f847c32f4d8c111ed00e87"))
raise unless e==d && a[277]["type"]=="::String"
rules={280=>["R",279,:open],830=>["R?",:with_lock],817=>["R?",830,824,:around_create]}
args={280=>"{ io: ::File, filename: ::String }",830=>"",817=>""}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,rules:rules,args:args,
  premises:["standard File.open passes normal block result after cleanup",
    "two one-positional attachment blocks receive keyword hash; zero-argument callbacks ignore input",
    "with_lock returns block result or nil on rollback; no nonlocal break; normal and next typed",
    "manual source mapping; no post-return open handle guarantee"],
  withdrawal:"invalidate on call convention, prefix or API changes"}))
apply_overlay(prior,out,a,e,d,rules,yields:args)
code=File.read(File.join(__dir__,"LockedTail.lean"))
args.each do |i,arg|
  row=a[i-2]
  f=row.fetch("path")
  _,kind,name,_=row.fetch("key")
  methods=RBS::Parser.parse_signature(File.read("#{out}/sig/#{f}")).last.first.members.grep(RBS::AST::Members::MethodDefinition)
  ms=methods.select{|m|m.name.to_s==name && m.kind==(kind=="true" ? :singleton : :instance)}
  raise unless ms.one? && ms.first.overloads.one?
  m=ms.first.overloads.first.method_type
  raise unless m.type_params.map(&:name)==[:R] && m.block.required &&
    m.block.type.required_positionals.map{|p|p.type.to_s}==(arg.empty? ? [] : [arg])
  r=m.type.return_type
  nullable=r.is_a?(RBS::Types::Optional)
  r=r.type if nullable
  vars=[m.block.type.return_type,r]
  raise unless vars.all?{|v|v.is_a?(RBS::Types::Variable) && v.name==:R}
  names=vars.map{|v|v.name.to_s.dump}.join(" ")
  [nullable,!nullable].each do |flag|
    code+="\nexample : LockedTail.accepts #{i!=280} #{flag} #{names} = #{flag==nullable} := rfl\n"
  end
end
path="#{out}/Check.lean"
File.write(path,code)
log,ok=Open3.capture2e("lean",path)
puts log
raise unless ok.success? && !log.include?("sorryAx")
