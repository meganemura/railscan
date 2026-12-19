require_relative "slot_audit"
require_relative "project_slots"
derived,root,saved,index,ledger,exits,dir = ARGV
project = ProjectSlots.run(derived,saved,ledger)
audit = SlotAudit.new(root,saved,index)
ids = audit.unique(audit.load_json(index))
facts,results = %w[facts results].map { audit.load_json("#{saved}/full/#{_1}.json") }
table = Derived.slots(facts,results)
removed = []
audit.load_json(ledger).fetch("records").each do |r|
  key = r.fetch("key")
  row = ids.delete(key)
  raise unless row && File.file?("#{dir}/#{row.fetch("file")}")
  values = audit.types(dir,key,row)
  target = table.fetch([key[3],r.fetch("kind")=="singleton",key[4]])
  raise unless values.size == r["slots"].size
  r["slots"].zip(values).each do |s,v|
    raise [key,v].inspect unless [s["original"],s["type"]].include?(v)
    next unless s["state"]=="conditional"
    dest,field = s["slot"].zero? ? [target,"result"] : [target["params"],s["parameter"]]
    next unless dest[field] == false
    if v == s["type"]
      dest[field] = true
    else
      removed << [key.last(2),s["slot"]]
    end
  end
end
raise unless ids.empty?
extra = audit.load_json(exits)
raise unless extra["verified"] == false && extra["boot"] == project[:hashes][1]
extra.fetch("edits").each do |e|
  owner,singleton,name = e.fetch("key")
  raise unless facts.dig("inputs","files",e.fetch("path")) == e.fetch("sha")
  dest = table.fetch(e["key"])
  raise if dest.fetch("result")
  decls = RBS::Parser.parse_signature(File.read("#{dir}/#{e.fetch("file")}")).last
  members = decls.select { _1.respond_to?(:members) && _1.name.to_s == owner }.flat_map(&:members)
  ms = members.grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s == name && _1.kind == (singleton ? :singleton : :instance) }
  raise unless ms.one? && ms.first.overloads.one? && ms.first.overloads.first.method_type.type.return_type.to_s == e.fetch("type")
  dest["result"] = true
end
puts JSON.generate({verified:false,removed:,summary:Derived.summary(table)})
if ENV["METHOD_LEDGER"]
  File.write(ENV.fetch("METHOD_LEDGER"),JSON.generate({boot:audit.hash("#{saved}/full/facts.json"),
    signatures:audit.manifest(dir),methods:table.map { |k,v| v.merge(key:k) }}))
end
