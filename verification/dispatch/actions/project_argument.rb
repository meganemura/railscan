require "json"
require "prism"
require "digest"
require "fileutils"
require "rbs"
root,out,saved = ARGV
prefix = "#{out}/#{File.basename(saved)}-full"
dest = prefix+"-projected"
FileUtils.mkdir_p(dest)
FileUtils.cp_r("#{prefix}-guarded/.",dest)
rows = JSON.parse(File.read(prefix+".json"))
edits = rows.filter_map do |r|
  next unless r["status"] == "unknown" && r["match"] && r["old"] == "untyped"
  src = File.binread("#{root}/#{r['path']}")
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  n = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  next unless n && n.parameters&.requireds&.one? && n.parameters.compact_child_nodes.one? &&
    Prism::RequiredParameterNode === n.parameters.requireds.first && Prism::StatementsNode === n.body && n.body.body.one?
  val = n.parameters.requireds.first.name
  stmt = n.body.body.first
  next unless Prism::InstanceVariableWriteNode === stmt && Prism::LocalVariableReadNode === stmt.value && stmt.value.name == val
  path = "#{dest}/#{r['file']}"
  text = File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r['file']}")
  original = "  def #{r['name']}: (untyped #{val}) ?{ (?) -> untyped } -> untyped\n"
  next unless text.lines.count(original) == 1
  signature = "  def #{r['name']}: [A] (A #{val}) ?{ (?) -> untyped } -> A\n"
  text.sub!(original,signature)
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("owner","name","sha","path","byte","hosts").merge(signature:,ivar:stmt.name,
    premise:"ordinary assignment on normal completion; no invariant inferred for the ivar")
end
p edits.map { _1[:signature] }
File.write(prefix+"-projection.json",JSON.pretty_generate(edits))
