# frozen_string_literal: true
require_relative "aligned_exit"

# Follow only normal branches; a possibly absent first element must remain
# visible in the checker. Never write a global type for a transient ivar.
module RestExit
  module_function
  def adjacent(fn,name)
    return unless Prism::StatementsNode === fn.body
    fn.body.body.each_cons(2) do |write,call|
      next unless Prism::InstanceVariableWriteNode === write && Prism::CallNode === call &&
        call.name==name && !call.receiver && !call.block && call.arguments&.arguments&.one?
      arg = call.arguments.arguments.first
      source = write.value
      next unless Prism::InstanceVariableReadNode === arg && write.name==arg.name &&
        Prism::CallNode === source && !source.block && !source.safe_navigation? &&
        Prism::InstanceVariableReadNode === source.receiver
      return [source.receiver.name.to_s,source.name.to_s,write.name.to_s,call.location.start_offset]
    end
    nil
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,facts,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest==data["boot"]
  entries = data["evidence"]
  target,*others = entries.select { |e| e["origin"].is_a?(Hash) && e["origin"]["rest_entry"] && e["origin"]["rest_entry"]["split"]["method"]==e["key"].last }
  raise unless target && others.empty? && target["after"].end_with?(" -> bool?")
  host = target["key"].first
  origin = target["origin"]["rest_entry"]
  model = origin["model"]
  hosts = JSON.parse(File.read(facts))["namespaces"].select { _1["includes"]&.include?(host) }
  raise unless hosts.map { "::"+_1["name"] }==[model]
  texts = data["sources"].to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  raise if File.exist?(out)
  base = AlignedExit.contracts(root)
  origin["sites"].each do |path,range,kind|
    next unless path.start_with?("app/controllers/")
    cls = Prism.parse(texts.fetch(path)).value.statements.body.first
    owner = cls.constant_path.slice
    fns = cls.body.body.grep(Prism::DefNode)
    fn = fns.find { |f| f.location.start_offset<=range.first && range.last<=f.location.end_offset } or raise
    proof = {path:,range:,target:target["key"],model:,kind:,host:,assumes:"ordinary sole host, nil receiver raises rather than returning, no overrides, missing method handlers, reflective entry or intervening field mutation. Withdraw on input, lookup, boot or source change."}
    rel = path.delete_prefix("app/controllers/").sub(/\.rb$/,".rbs")
    sig = File.read(File.join(root,rel))
    key = [owner,"instance",fn.name.to_s]
    raise if entries.any? { _1["key"]==key }
    lines = sig.lines.take_while { _1.chomp!="end" }.map(&:chomp).grep(/^  (private )?def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/)
    raise unless lines.one?
    before = lines.first
    after = before.delete_suffix("untyped")+"bool?"
    if kind=="rest"
      raise unless fn.body.body.last.location.start_offset==range.first &&
        Digest::SHA256.hexdigest(fn.slice)==origin.dig("split","edge","caller")
      proof[:nil_head] = "NoMethodError; preserve diagnostic on empty array"
    elsif kind=="default"
      callers = fns.filter_map { |f| RestExit.adjacent(f,fn.name) }
      raise unless callers.one? && texts.values.sum { _1.scan(Regexp.new(Regexp.escape(fn.name.to_s))).size }==2
      ivar,producer,field,site = callers.first
      setup = entries.select { |e| cls.body.body.any? { |n| n.slice=="include #{e["key"].first}" } && e["key"].last=="set_"+ivar.delete_prefix("@") }
      raise unless setup.one? && setup.first["after"].end_with?("(::Array[::#{origin['host']}] | ::#{origin['host']})")
      source = [origin["host"],"instance",producer]
      contract = base.fetch(source)
      raise unless contract[:types]==[model] && contract[:sources].one?
      raise unless fn.parameters.compact_child_nodes.one? && fn.parameters.requireds.one?
      arg = fn.parameters.requireds.first.name
      raise unless fn.body.slice.match?(/\Aif (\w+) = params\[:\w+\]&\.to_i\s+#{arg}\.#{Regexp.escape(target["key"].last)} \1\s+end\z/)
      proof.merge!(setup:setup.first["key"],source:,contract:,field:,site:,normal:"setup callback dominates or receiver raises, ordinary array does not handle producer; false guard returns nil")
      after = after.sub("(untyped #{arg})","(#{model} #{arg})") if ENV["HOLD_FIELD"]!="1"
    else
      raise kind
    end
    sig = sig.sub(before) { after }
    puts after
    entries << {key:,boot:data["boot"],before:,after:,origin:proof}.transform_keys(&:to_s)
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
