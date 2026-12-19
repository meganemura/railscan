require "json"
require "rbs"
require "digest"
require "fileutils"
base,locked,out=ARGV
raise if File.exist?(out)
pins={"transactions"=>"554f7c061e14b7c38b95395a9d96bd210023355019bea1e91d88cc309354684e","persistence"=>"160a406910c707f2bf9daf77882a4d1c5bf3b395249a4f8bc678611cfcf7fc05","database_statements"=>"a44aae8031d54020cf3f5414d7f95357e7c8e02b5e3efd5486fdfe7a2327f377"}
pins.each{|stem,h|raise stem unless Digest::SHA256.file(locked+"/"+stem+".rb").hexdigest==h}
plan={}
%w[account leaf page oauth/access_token oauth/client session account/joinable].each do |stem|
  path=stem+".rbs"
  text=File.read(base+"/"+path)
  edits=[]
  RBS::Parser.parse_signature(text).last.each do |decl|
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.kind==:instance
      next unless m.name==:update! || (stem=="oauth/client" && %i[trust distrust].include?(m.name)) ||
        (stem=="account/joinable" && m.name==:reset_join_code)
      m.overloads.each do |overload|
        loc=overload.method_type.type.return_type.location
        edits<<[loc.end_pos,decl.name.to_s,m.name] if loc.source=="true"
      end
    end
  end
  raise stem if edits.empty?
  plan[path]=[Digest::SHA256.hexdigest(text),edits]
  edits.sort.reverse_each{|pos,_,_|text.insert(pos,"?")}
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(out+"/"+path))
  File.write(out+"/"+path,text)
end
File.write(out+".json",JSON.pretty_generate({pins:pins,plan:plan,requires:"standard AR save!, update!, transaction, callback dispatch; no nonlocal bypass, no implication about persistence",verified:false,rename:false}))
p plan.transform_values{|_,e|e.size}
