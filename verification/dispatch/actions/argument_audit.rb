require "rbs"
require "digest"
require "json"
methods,run,out=ARGV
data=JSON.parse(File.read(methods))
input=JSON.parse(File.read(run+".json"))
raise unless input["boot"]==data["boot"] && input["verified"]==false
table=data["methods"].to_h { |r| [r["key"],r] }
expected=table.flat_map { |key,r| r["params"].filter_map { |name,b| [key,name] unless b } }
rows=input.fetch("rows")
raise unless rows.map { _1.values_at("key","param") }.tally == expected.tally
active=rows.select { _1["type"] }
seen=[]
paths=Dir.glob("**/*.rbs",base:run)
raise unless paths.sort==data["signatures"].keys.sort
paths.each do |file|
  digest=Digest::SHA256.file("#{run}/#{file}").hexdigest
  next if digest==data["signatures"][file]
  src=File.read("#{run}/#{file}")
  reversions=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[decl.name.to_s,m.kind==:singleton,m.name.to_s]
      active.select { _1["key"]==key }.each do |r|
        raise if seen.include?(r) || !r["reasons"].empty? || r["paths"].empty? || !m.overloads.one?
        arg=m.overloads.first.method_type.type.required_positionals.fetch(r.fetch("index"))
        raise unless arg.name.to_s==r["param"] && arg.type==RBS::Parser.parse_type(r["type"])
        raise unless r["paths"].map(&:last).uniq.sort.join(" | ")==r["type"]
        loc=arg.type.location
        a,b=loc.start_pos,loc.end_pos
        if r["type"]=="(#{loc.source})" && src[(a-1)...(b+1)]==r["type"]
          a-=1
          b+=1
        end
        reversions << [a,b]
        table.fetch(key)["params"][r["param"]]=true
        seen << r
      end
    end
  end
  reversions.sort.reverse_each { |a,b| src[a...b]="untyped" }
  raise file unless Digest::SHA256.hexdigest(src)==data["signatures"].fetch(file)
  data["signatures"][file]=digest
end
raise unless seen.size==active.size
counts=table.values.map do |m|
  flags=[m["result"],*m["params"].values]
  flags.all? ? "full" : flags.any? ? "partial" : "none"
end.tally
data["argument_proof"]=Digest::SHA256.file(run+".json").hexdigest
data["verified"]=false
File.write(out,JSON.generate(data))
p [counts,table.values.sum { _1["params"].values.count(true) },active.map { _1["visibility"] }.tally,active.sum { _1["paths"].size }]
