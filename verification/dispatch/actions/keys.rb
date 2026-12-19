require "json"
require "prism"
require "digest"
require "rbs"
root,out,saved,run = ARGV
prefix = "#{out}/#{File.basename(saved)}-full"
rows = JSON.parse(File.read(prefix+".json"))
report = JSON.parse(File.read(prefix+"-permission.json"))
calls = JSON.parse(File.read("#{run}/after.json"))["files"].to_h { [_1["path"],_1["calls"]] }
diag = JSON.parse(File.read("#{run}/changes.json"))["added"]
def keys(node)
  case node
  when Prism::NilNode then []
  when Prism::SymbolNode then [node.unescaped]
  when Prism::ArrayNode then node.elements.flat_map { keys(_1) }
  when Prism::IfNode then keys(node.statements.body.first)+keys(node.subsequent.statements.body.first)
  else raise node.type.to_s
  end
end
audits = report["restored"].map do |file,name|
  r = rows.find { _1["file"] == file && _1["name"] == name }
  src = File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  defn = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  raise unless defn.body.body.one?
  expr = defn.body.body.first
  added = []
  if expr.name == :merge
    added = expr.arguments.arguments.first.elements.map { _1.key.unescaped }
    expr = expr.receiver
  end
  filters = case expr.name
  when :permit then expr.arguments.arguments.flat_map { keys(_1) }
  when :expect then keys(expr.arguments.arguments.first.elements.first.value)
  else raise expr.name.to_s
  end
  destinations = diag.filter_map do |path,start,code,_|
    next unless code == "Ruby::UnresolvedOverloading"
    line = calls.fetch(path).select { _1["start"]["line"] == start["line"] }
    next unless line.any? { _1["method_decls"] == ["#{r['owner']}##{name}"] }
    c = line.find { _1["start"] == start }
    model = c["receiver_type"].scan(/::[A-Z]\w*/).uniq.fetch(0)
    sig = report["ledger"].find { _1.first == model }.fetch(2)
    decl = RBS::Parser.parse_signature(File.read("#{saved}/full/sig/sigfactory/#{sig}")).last.find { _1.name.to_s == model }
    setters = decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind == :instance }.map { _1.name.to_s }
    missing = (filters+added).reject { setters.include?(_1+"=") }
    {model:,path:,start:,missing:}
  end
  raise if destinations.empty?
  p [name,destinations.first[:model],filters.size,added,destinations.first[:missing]]
  {file:,name:,filters:,added:,destinations:}
end
File.write(prefix+"-keys.json",JSON.pretty_generate(audits))
