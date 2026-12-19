require "rbs"
require_relative "shell290"
parser,dir=ARGV
rows=JSON.parse(File.read("#{dir}/all291.json"))
seen={}
out=["module Parser"]
rows.each do |report|
  name=report.fetch("name")
  source=File.read("#{parser}/lib/parser/#{name.downcase}.rb")
  sha=Digest::SHA256.hexdigest(source)
  methods={}
  Prism.parse(source).value.breadth_first_search do |n|
    if Prism::DefNode===n
      raise if methods.key?(n.name)
      methods[n.name]=n
    end
    false
  end
  out<<"  class #{name}"
  report.fetch("rows").each do |r|
    raise unless r["sha"]==sha
    next unless r["status"]=="outer_only"
    line,m=r.fetch("key")
    d=methods.fetch(m.to_sym)
    raise unless d.location.start_line==line && d.parameters.requireds.length==3 &&
      JSON.parse(JSON.generate(Shell290.proof(d)))==r.fetch("cert") && r["cert"]
    raise if seen[[name,m]]
    seen[[name,m]]=true
    out<<"    def #{m}: (untyped, untyped, untyped) -> ::Array[untyped]"
  end
  out<<"  end"
end
out<<"end"
text=out.join("\n")+"\n"
parsed=RBS::Parser.parse_signature(text).last
raise unless parsed.first.members.sum{|c|c.members.size}==seen.size
File.write("#{dir}/outer292.rbs",text)
p partial_returns:seen.size,complete:0
