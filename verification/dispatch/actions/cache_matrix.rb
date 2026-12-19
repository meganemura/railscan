require "json"
root=ARGV.fetch(0)
def calls(path)
  JSON.parse(File.read(path))["files"].flat_map do |f|
    Array(f["calls"]).map { |c| [[f["path"],c["start"],c["end"],c["method_name"]], c.slice("return_type","method_decls","kind")] }
  end.to_h
end
base=calls("#{root}/00-run/after.json")
results=%w[00 10 01 11].to_h do |mode|
  ledger=JSON.parse(File.read("#{root}/#{mode}.json")).fetch("ledger")
  expected=ledger.select { _1["hit"] }.flat_map { |r| r["entries"].map { |line,*| [r["path"],line,r["wrapper"],r["tuple"]] } }
  cur=calls("#{root}/#{mode}-run/after.json")
  raise unless base.size==cur.size
  changed=base.filter_map do |k,v|
    other=cur.fetch(k)
    next if v==other
    raise [k,v,other].inspect unless v["return_type"]=="untyped" && v["method_decls"]==other["method_decls"]
    [k.first,k[1]["line"],k.last,other["return_type"]]
  end
  raise [changed,expected].inspect unless changed.tally==expected.tally
  p [mode,changed.size]
  [mode,changed]
end
raise unless results["10"]+results["01"]==results["11"] || (results["10"]+results["01"]).tally==results["11"].tally
File.write("#{root}/delta.json",JSON.pretty_generate(results))
