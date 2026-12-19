require "digest"
require "json"
require "rbs"

baseline,dir,enq,extras,writers,copy,out,*additional=ARGV
data=JSON.parse(File.read(baseline))
proofs=[enq,extras,writers,copy,*additional].map do |path|
  proof=JSON.parse(File.read(path))
  raise path unless proof["boot"]==data.fetch("boot") && proof["verified"]==false
  proof
end
rows=data.fetch("methods").to_h { [_1["key"],_1] }
raise unless rows.size==data["methods"].size
expected={}
add=lambda do |key,type|
  raise key.inspect if expected.key?(key) || rows.fetch(key)["result"]
  expected[key]=type
end
proofs[0]["edits"].each { add.call(["::#{_1["owner"]}",false,_1["name"]],_1["type"]) }
proofs[1]["edits"].each { add.call(_1["key"],_1["type"]) }
proofs[2]["plans"].each { |key,_| add.call(key,:identity) }
proofs.drop(3).each { |proof| proof.fetch("plans").each { |key,p| add.call(key,p.fetch("type")) } }
paths=Dir.glob("**/*.rbs",base:dir).sort
raise unless paths==data.fetch("signatures").keys.sort
seen=[]
paths.each do |path|
  file="#{dir}/#{path}"
  next if Digest::SHA256.file(file).hexdigest==data["signatures"].fetch(path)
  RBS::Parser.parse_signature(File.read(file)).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[decl.name.to_s,m.kind==:singleton,m.name.to_s]
      next unless expected.key?(key)
      raise unless m.overloads.one? && !seen.include?(key)
      mt=m.overloads.first.method_type
      if expected[key]==:identity
        arg=mt.type.required_positionals.fetch(0).type
        raise unless mt.type_params.map(&:name)==[:Value] && arg.is_a?(RBS::Types::Variable) &&
          arg.name==:Value && arg==mt.type.return_type
      else
        raise key.inspect unless mt.type.return_type==RBS::Parser.parse_type(expected[key])
      end
      seen << key
      rows.fetch(key)["result"]=true
    end
  end
end
raise unless seen.size==expected.size
counts=rows.values.map do |r|
  flags=[r["result"],*r["params"].values]
  flags.all? ? :full : flags.any? ? :partial : :none
end.tally
data["signatures"]=paths.to_h { [_1,Digest::SHA256.file("#{dir}/#{_1}").hexdigest] }
data["verified"]=false
data["proofs"]=[enq,extras,writers,copy,*additional].map { Digest::SHA256.file(_1).hexdigest }
File.write(out,JSON.generate(data))
p [counts,rows.values.count { _1["result"] },rows.values.sum { _1["params"].values.count(true) },expected.values.tally]
