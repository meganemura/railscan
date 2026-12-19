# Standalone producer experiment. No new permission to call a model writer.
require "json"
require "digest"
require "fileutils"
require "prism"
require "rbs"

def producer(fn)
  return unless Prism::StatementsNode===fn.body && fn.body.body.one?
  op=fn.body.body.first
  return unless Prism::CallNode===op && !op.block && !op.safe_navigation?
  merged=[]
  if op.name==:merge
    hash=op.arguments&.arguments&.first
    return unless op.arguments&.arguments&.one? && Prism::KeywordHashNode===hash &&
      hash.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key && Prism::CallNode===_1.value && !_1.value.arguments && !_1.value.block && Prism::InstanceVariableReadNode===_1.value.receiver }
    merged=hash.elements.map { _1.key.unescaped }
    op=op.receiver
  end
  return unless Prism::CallNode===op && !op.block && !op.safe_navigation? && op.arguments
  case op.name
  when :permit
    req=op.receiver
    return unless Prism::CallNode===req && req.name==:require && req.receiver&.slice=="params" &&
      !req.block && !req.safe_navigation? && req.arguments&.arguments&.one? && Prism::SymbolNode===req.arguments.arguments.first
    filters=op.arguments.arguments
  when :expect
    hash=op.arguments.arguments.first
    return unless op.receiver&.slice=="params" && op.arguments.arguments.one? && Prism::KeywordHashNode===hash && hash.elements.one?
    pair=hash.elements.first
    return unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key && Prism::ArrayNode===pair.value
    filters=pair.value.elements
  else return
  end
  return if filters.empty? || filters.any? { !(Prism::SymbolNode===_1) }
  {operation:op.name,filters:filters.map(&:unescaped),merged:}
end

if $PROGRAM_NAME==__FILE__
  root,prefix,saved,prior,dest=ARGV
  raise if File.exist?(dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  FileUtils.cp_r(prior,dest)
  keys=JSON.parse(File.read(prefix+"-keys.json"))
  added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
    next unless r["match"] && r["old"]=="untyped" && r["hosts"]==[r["owner"]]
    audit=keys.find { _1.values_at("file","name")==r.values_at("file","name") }
    next unless audit && audit["destinations"].any? { _1["missing"].any? }
    src=File.binread("#{root}/#{r["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    fn=Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode===n && n.name_loc.start_offset==r["byte"] }
    proof=producer(fn) or next
    raise unless proof.values_at(:filters,:merged)==audit.values_at("filters","added")
    next if ENV["REVOKE"]==proof[:operation].to_s
    path="#{dest}/#{r["file"]}"
    text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
    pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
    next unless text.scan(pattern).one?
    type="::ActionController::Parameters"
    text.sub!(pattern) { "#{$1}#{type}" }
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path,text)
    r.slice("owner","name","path","byte","sha").merge(type:,proof:,audit:,consumer_authorized:false)
  end
  p added.map { [_1["name"],_1[:type]] }
  File.write(dest+".json",JSON.pretty_generate({added:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["normal Rails Parameters dispatch and request values; no custom permit on scalar or Array",
      "only successful permit/merge or single nested hash expect; no claim on model setters"]}))
end
