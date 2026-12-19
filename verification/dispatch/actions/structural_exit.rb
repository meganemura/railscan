require_relative "forward_exit"

# A sufficient caller contract. No assertion that every caller implements it.
def forwarding(fn)
  return unless Prism::StatementsNode===fn.body && fn.parameters&.requireds&.one? &&
    fn.parameters.compact_child_nodes.one? && fn.body.body.size==2
  local,send=fn.body.body
  arg=fn.parameters.requireds.first
  return unless Prism::LocalVariableWriteNode===local && local.name!=arg.name &&
    Prism::CallNode===send && Prism::LocalVariableReadNode===send.receiver &&
    send.receiver.name==arg.name && !send.safe_navigation? && !send.block && send.arguments&.arguments&.one?
  return unless all(fn,Prism::ReturnNode).empty? && all(fn,Prism::BlockNode).empty?
  hash=send.arguments.arguments.first
  return unless Prism::KeywordHashNode===hash && hash.elements.one?
  pair=hash.elements.first
  return unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key &&
    Prism::RangeNode===pair.value && !pair.value.right && Prism::CallNode===pair.value.left
  start=pair.value.left
  return unless start.arguments&.slice==local.name.to_s && !start.block && !start.safe_navigation? &&
    Prism::ConstantReadNode===start.receiver && Prism::CallNode===local.value
  {arg:arg.name,key:pair.key.unescaped,method:send.name,offset:send.message_loc.start_offset,
    producer:start.receiver.slice,start:start.name,input:local.value.name,expression:pair.value.slice}
end

def interval_source(helper,rule)
  mod=all(helper,Prism::ModuleNode).find { _1.constant_path.slice==rule[:producer] } or return
  methods=mod.body.body.grep(Prism::DefNode)
  start=methods.find { _1.name==rule[:start] && _1.receiver&.slice=="self" } or return
  input=methods.find { _1.name==rule[:input] && !_1.receiver } or return
  return unless start.body.slice=="length[:dur].public_send(length[:intv].downcase).ago"
  units=mod.body.body.grep(Prism::ConstantWriteNode).find { _1.name==:TIME_INTERVALS } or return
  names=units.value.receiver.elements.map { _1.value.unescaped.downcase }
  return unless (names-%w[hour day week month year]).empty? && input.body.slice.include?("TIME_INTERVALS[m[2]]")
  {units:names,body:start.body.slice,byte:input.name_loc.start_offset,line:input.location.start_line}
end

if $PROGRAM_NAME==__FILE__
  root,prefix,saved,prior,dest=ARGV
  raise if File.exist?(dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  FileUtils.cp_r(prior,dest)
  rows=JSON.parse(File.read(prefix+".json")).filter_map do |r|
    next unless r["match"] && r["old"]=="untyped" && r["hosts"].any?
    src=File.binread("#{root}/#{r["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    fn=all(Prism.parse(src).value,Prism::DefNode).find { _1.name_loc.start_offset==r["byte"] }
    rule=forwarding(fn) or next
    hosts=facts["controllers"].select { _1.dig("defined",r["name"])==r.slice("path","line") }
    next unless hosts.map { _1["name"] }.sort==r["hosts"].sort
    bindings=hosts.map { _1.dig("defined",rule[:input].to_s) }.uniq
    next unless bindings.one? && bindings.first
    path=bindings.first.fetch("path")
    helper=File.binread("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(helper)
    raise unless facts.dig("inputs","files",path)==sha
    proof=interval_source(Prism.parse(helper).value,rule) or next
    next unless proof[:line]==bindings.first["line"] && ENV["MODE"]=="structural"
    interface="::_Forward#{Digest::SHA256.hexdigest(rule.to_json)[0,12]}"
    range="::Range[(::ActiveSupport::TimeWithZone | ::Time)?]"
    signature="[Result] (#{interface}[Result] #{rule[:arg]}) ?{ (?) -> untyped } -> Result"
    file="#{dest}/#{r["file"]}"
    text=File.read(File.exist?(file) ? file : "#{saved}/full/sig/sigfactory/#{r["file"]}")
    pattern=/^(  private def #{Regexp.escape(r["name"])}: )\(untyped #{rule[:arg]}\) \?\{ \(\?\) -> untyped \} -> untyped$/
    next unless text.scan(pattern).one?
    text.sub!(pattern) { "#{$1}#{signature}" }
    text << "\ninterface #{interface}[out Result]\n  def #{rule[:method]}: (#{rule[:key]}: #{range}) -> Result\nend\n"
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file,text)
    r.slice("owner","name","byte","path","sha","hosts").merge(rule:,proof:,interface:,signature:,helper:path,helper_sha:sha)
  end
  p rows.map { [_1["name"],_1["hosts"].size,_1[:signature]] }
  File.write(dest+".json",JSON.pretty_generate({rows:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["standard integer duration and ago producing zone time or Time on normal return",
      "the argument implements the extracted public keyword protocol for every admitted range",
      "unmodified helper, constant tables and local bindings; no evidence of actual caller identity"]}))
end
