require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"

# Model the multi-id overload separately. Exclude it only when the same
# truthy guard entails a required operation absent on Array.
def guarded_lookup(fn,models)
  return unless Prism::StatementsNode === fn.body && fn.body.body.size==4
  first,fallback,guard,last=fn.body.body
  return unless Prism::LocalVariableWriteNode === first && Prism::LocalVariableReadNode === last && last.name==first.name
  return unless [fallback,guard].all? { Prism::IfNode === _1 && !_1.subsequent && _1.statements&.body&.one? }
  op=fallback.statements.body.first
  return unless Prism::LocalVariableOrWriteNode === op && op.name==first.name
  a,b=first.value,op.value
  return unless [a,b].all? { Prism::CallNode === _1 && !_1.block && !_1.safe_navigation? && _1.arguments&.arguments&.one? }
  return unless a.name==:find_by && b.name==:find && Prism::KeywordHashNode === a.arguments.arguments.first
  return unless [a.receiver,b.receiver].all? { Prism::CallNode === _1 && _1.name==:preload && !_1.block && Prism::ConstantReadNode === _1.receiver }
  model=a.receiver.receiver.slice
  return unless model==b.receiver.receiver.slice && models.include?(model)
  pred=fallback.predicate
  return unless Prism::CallNode === pred && pred.safe_navigation? && !pred.block && !pred.arguments && Prism::InstanceVariableReadNode === pred.receiver
  return if fn.breadth_first_search { |x| x.type.to_s.match?(/(?:instance|local)_variable_.*write_node/) && ![first,op].include?(x) }
  both=guard.predicate
  return unless Prism::AndNode === both && both.right.slice==last.slice && both.left.slice==pred.receiver.slice
  setter=guard.statements.body.first
  return unless Prism::CallNode === setter && setter.receiver&.slice==last.slice && setter.attribute_write? && !setter.safe_navigation?
  return if fn.breadth_first_search { |x| Prism::ReturnNode === x || Prism::BlockNode === x }
  ["::#{model}?",{axioms:%w[find_by preload find],guard:both.slice,required:setter.name,
    paths:{hit:model,miss:"nil",scalar:model,multi:"raises before normal exit"},
    assumptions:["guard receiver nil or truthy (false&.send can run), unchanged by intervening calls",
      "Array has no #{setter.name} or method_missing implementing it", "no local rebinding via arguments or effects"]}]
end

if $PROGRAM_NAME==__FILE__
  root,prefix,saved,prior,dest=ARGV
  raise if File.exist?(dest)
  FileUtils.cp_r(prior,dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
    next unless r["match"] && r["old"]=="untyped" && r["hosts"].any?
    site=r.slice("path","line")
    hosts=facts["controllers"].select { _1.dig("defined",r["name"])==site }.map { _1["name"] }
    next unless hosts.sort==r["hosts"].sort
    src=File.binread("#{root}/#{r["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    fn=Prism.parse(src).value.breadth_first_search { |x| Prism::DefNode === x && x.name_loc.start_offset==r["byte"] }
    type,proof=guarded_lookup(fn,facts["models"].map { _1["name"] })
    next unless type && !ENV["WITHOUT_LOOKUP"]
    path="#{dest}/#{r["file"]}"
    text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
    pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
    next unless text.scan(pattern).one?
    text.sub!(pattern) { "#{$1}#{type}" }
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path,text)
    r.slice("path","sha","owner","name","byte","hosts").merge(type:,proof:)
  end
  p added
  File.write(dest+".json",JSON.pretty_generate({added:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["closed recorded hosts; stable public Rails finder dispatch, no hidden guard writes"]}))
end
