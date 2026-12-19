require "json"
require "prism"
require "digest"
require "fileutils"
require "rbs"

# Miss-only facts never suffice to type a normal return from fetch.
def cache_rule(expr,folder)
  return unless Prism::CallNode === expr && expr.name == :fetch && expr.receiver&.slice == "Rails.cache"
  return unless Prism::BlockNode === expr.block && expr.block.body.body.one?
  key,opts = expr.arguments.arguments
  return unless [Prism::StringNode,Prism::InterpolatedStringNode].include?(key.class)
  return unless Prism::KeywordHashNode === opts && opts.elements.map { _1.key.slice } == ["expires_in:"]
  body = expr.block.body.body.first
  case body
  when Prism::StringNode,Prism::InterpolatedStringNode
    type = "::String"
  when Prism::CallNode
    return unless body.name == :new && Prism::ConstantReadNode === body.receiver && !body.block
    type = "::"+body.receiver.slice
    return unless Dir.glob("#{folder}/**/*.rbs").any? { |path| File.read(path).lines.any? { _1.chomp == "class #{type}" } }
  else return
  end
  [type,{miss:body.slice,key:key.slice,hit:"all historical, concurrent and normalized-key writers return #{type}; serializer preserves type",
    axiom:"Rails.cache.fetch returns hit or normally completed block; ordinary constructor"}]
end

def branch_rule(body,models)
  return unless body.size == 2
  assign,test = body
  return unless Prism::InstanceVariableWriteNode === assign && Prism::IfNode === test
  query = assign.value
  return unless Prism::CallNode === query && query.name == :find_by && Prism::ConstantReadNode === query.receiver
  return unless test.predicate.slice == "#{assign.name}.nil?" && Prism::ElseNode === test.subsequent
  yes,no = [test,test.subsequent].map { _1.statements.body.one? && _1.statements.body.first }
  return unless Prism::CallNode === yes && !yes.receiver && yes.name == :redirect_to && !yes.block
  return unless Prism::InstanceVariableWriteNode === no
  call = no.value
  return unless Prism::CallNode === call && call.name == :where && !call.block && !call.safe_navigation?
  return unless call.arguments&.arguments&.one? && Prism::KeywordHashNode === call.arguments.arguments.first
  assoc = call.receiver
  return unless Prism::CallNode === assoc && !assoc.arguments && !assoc.block && !assoc.safe_navigation? && assoc.receiver&.slice == assign.name.to_s
  model = models.find { _1["name"] == query.receiver.slice }
  info = model&.fetch("associations")&.find { _1["name"] == assoc.name.to_s }
  return unless info && info["collection"] && !info["held"] && !info["scoped"] && info["extensions"].empty?
  ["(::Integer | ::ActiveRecord::Relation)",{query:query.slice,guard:test.predicate.slice,absent:yes.slice,present:no.slice,info:,
    axiom:"stable ivar, ordinary find_by and collection.where(hash); Instrumentation#redirect_to status integer"}]
end

root,prefix,saved,dest = ARGV
folder = "#{saved}/full/sig/sigfactory"
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
raise if File.exist?(dest)
FileUtils.cp_r(prefix+"-projected",dest)
changes = JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless r["old"] == "untyped" && r["match"] && r["hosts"] == [r["owner"]]
  source = File.binread("#{root}/#{r['path']}")
  raise unless Digest::SHA256.hexdigest(source) == r["sha"] && facts.dig("inputs","files",r["path"]) == r["sha"]
  n = Prism.parse(source).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  next unless n && !n.receiver && Prism::StatementsNode === n.body
  file = r["file"]
  path = "#{dest}/#{file}"
  text = File.read(File.exist?(path) ? path : "#{folder}/#{file}")
  line = text.lines.select { _1.match?(/^  (private )?def #{Regexp.escape(r["name"])}: .* -> untyped$/) }
  next unless line.one?
  original = line.first
  body = n.body.body
  if body.one? && Prism::LocalVariableReadNode === body.first && n.parameters&.compact_child_nodes&.one? &&
    Prism::RequiredParameterNode === n.parameters.requireds.first && n.parameters.requireds.first.name == body.first.name
    val = body.first.name
    next unless original.include?(": (untyped #{val})")
    signature = original.sub(": (untyped #{val})",": [A] (A #{val})").sub(/ -> untyped$/, " -> A")
    deps = {identity:val}
  else
    type,deps = body.one? ? cache_rule(body.first,folder) : branch_rule(body,facts["models"])
    next unless type
    next if deps[:key] && (ENV["NO_CACHE"] || ENV["REVOKE"] == deps[:key])
    signature = original.sub(/ -> untyped$/, " -> #{type}")
  end
  text.sub!(original,signature)
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("path","sha","byte","owner","name","file").merge(deps:,signature:)
end
p changes.map { _1["name"] }
File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,rails:facts["rails"],
  boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,assumptions:["ordinary dispatch; no hidden exits or rebindings"]}))
