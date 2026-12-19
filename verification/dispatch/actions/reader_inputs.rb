require_relative "forward_exit"

# A caller obligation, not an assertion about the class of any observed value.
def reads_for(fn)
  return unless Prism::StatementsNode===fn.body && fn.body.body.size==2 && fn.parameters&.requireds&.one? &&
    fn.parameters.compact_child_nodes.one?
  binding,branch=fn.body.body
  return unless Prism::LocalVariableWriteNode===binding && Prism::HashNode===binding.value &&
    Prism::IfNode===branch && Prism::ElseNode===branch.subsequent
  argument=fn.parameters.requireds.first.name
  sends=[branch.statements,branch.subsequent.statements].map do |arm|
    call=arm.body.first
    return unless arm.body.one? && Prism::CallNode===call && !call.receiver && !call.block && call.arguments&.slice==binding.name.to_s
    {name:call.name.to_s,byte:call.message_loc.start_offset}
  end
  operations=binding.value.elements.map { |e| return unless Prism::AssocNode===e && Prism::SymbolNode===e.key; e.value }+[branch.predicate]
  return unless operations.all? { |v| Prism::CallNode===v && Prism::LocalVariableReadNode===v.receiver &&
    v.receiver.name==argument && !v.arguments && !v.block && !v.safe_navigation? }
  {argument:,methods:operations.map(&:name).uniq,sends:,guard:branch.predicate.slice}
end

root,prefix,saved,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
FileUtils.cp_r(prior,dest)
rows=JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless r["match"] && r["old"]=="untyped" && r["hosts"]==[r["owner"]]
  src=File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  tree=Prism.parse(src).value
  fn=all(tree,Prism::DefNode).find { _1.name_loc.start_offset==r["byte"] }
  proof=reads_for(fn) or next
  exports=all(tree,Prism::CallNode).select { _1.name==:helper_method && _1.arguments&.slice==":"+r["name"] }
  next unless exports.one?
  c=facts["controllers"].find { _1["name"]==r["owner"] }
  proof[:sends].each do |v|
    v[:defined]=c["defined"][v[:name]]
    v[:route]=facts["route_helpers"].include?(v[:name])
  end
  next unless ENV["MODE"]=="structural"
  vars=proof[:methods].each_index.map { |i| "Value#{i}" }
  name="::_Reads#{Digest::SHA256.hexdigest(proof[:methods].to_json)[0,12]}"
  file="#{dest}/#{r["file"]}"
  text=File.read(File.exist?(file) ? file : "#{saved}/full/sig/sigfactory/#{r["file"]}")
  signature="[#{vars.join(', ')}] (#{name}[#{vars.join(', ')}] #{proof[:argument]})"
  pattern=/^(  private def #{Regexp.escape(r["name"])}: )\(untyped #{proof[:argument]}\)/
  raise unless text.scan(pattern).one?
  text.sub!(pattern) { "#{$1}#{signature}" }
  text << "\ninterface #{name}[#{vars.map { 'out '+_1 }.join(', ')}]\n"
  proof[:methods].zip(vars).each { |op,v| text << "  def #{op}: () -> #{op==proof[:methods].last ? "(#{v} | false | nil)" : v}\n" }
  text << "end\n"
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  r.slice("owner","name","byte","path","sha").merge(proof:,signature:,export:exports.first.slice,return_status:"unresolved")
end
p rows
File.write(dest+".json",JSON.pretty_generate({rows:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["argument supports unconditional public sends; no claim of an actual invocation",
    "neither missing boot definitions nor missing named routes exclude dynamic lookup; leave return unchanged"]}))
