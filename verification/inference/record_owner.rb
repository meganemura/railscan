# frozen_string_literal: true
require_relative "boolean_chain"

module RecordOwner
  module_function
  def prove(fn,owner,c)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    chain = BooleanChain.infer(fn,[])
    return [:boolean_chain,chain] if chain
    n = fn.body.body.first
    return unless Prism::CallNode === n && !n.block && !n.safe_navigation?
    x = n.receiver
    return unless Prism::CallNode === x && x.slice==x.name.to_s
    states = %w[_Record _Unsaved].map { c[["#{owner}::#{_1}","instance",x.name.to_s]] }
    direct = c[[owner,"instance",x.name.to_s]]
    return if direct && states.first && direct[:types]!=states.first[:types]
    states[0] ||= direct
    case n.name
    when :present?
      return unless !n.arguments
    when :==
      return unless n.arguments&.arguments&.one? && Prism::StringNode === n.arguments.arguments.first &&
        states.map { _1&.dig(:types) }==[["::String"],["::String?"]]
    when :<
      return unless n.arguments&.slice=="Time.current" &&
        states.map { _1&.dig(:types) }==[["::ActiveSupport::TimeWithZone"],["::ActiveSupport::TimeWithZone?"]]
    else
      return
    end
    [n.name,n.slice,states]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,boot,out = ARGV
  raise if File.exist?(out)
  shadow = []
  data = JSON.parse(File.read(ledger))
  raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
  c = AlignedExit.contracts(root)
  JSON.parse(File.read(boot))["namespaces"].each do |ns|
    owner = ns["name"]
    next unless ns["kind"]=="class" && ns["superclass"]=="ApplicationRecord"
    names = ns["defined_methods"].filter_map do |m|
      name = m["name"]
      next unless !m["singleton"] && m["visibility"]=="public" && !c.key?([owner,"instance",name]) &&
        c.dig([owner+"::_Record","instance",name],:types)==["bool"]
      name
    end
    next if names.empty?
    path = "app/models/"+owner.gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rb"
    next unless data["sources"][path]
    src = File.read(File.join(app,path))
    sha = Digest::SHA256.hexdigest(src)
    raise unless data["sources"][path]==sha
    tree = Prism.parse(src)
    top = tree.value.statements.body.grep(Prism::ClassNode)
    next unless tree.success? && top.one? && top.first.constant_path.slice==owner
    file = path.delete_prefix("app/models/").delete_suffix(".rb")+".rbs"
    original = File.read(File.join(root,file))
    next unless original.lines[1].split.take(2)==["class","::"+owner]
    sig = original
    defs = top.first.body.body.grep(Prism::DefNode).reject(&:receiver)
    names.each do |name|
      fns = defs.select { _1.name.to_s==name }
      next unless fns.one?
      proof = RecordOwner.prove(fns.first,owner,c) or next
      section = original.split(/^interface ::#{Regexp.escape(owner)}::_Record$/).fetch(1).split(/^end$/).first
      lines = section.lines.map(&:chomp).grep(/^  def #{Regexp.escape(name)}: .* -> bool$/)
      next unless lines.one?
      key = [owner,"instance",name]
      prior = data["evidence"].select { _1["key"]==key }
      raise if prior.size>1
      next unless original.lines.take_while { _1.chomp!="end" }.include?("  include ::#{owner}::_Record\n")
      p key
      shadow << {"key"=>key,"boot"=>data["boot"],"before"=>nil,"after"=>lines.first,
        "origin"=>{path:,sha:,prior:,proof:,interface:owner+"::_Record",
          assumes:"Public source owner with stable dispatch. Rails present? and secure_compare boolean, String/nil equality and TimeWithZone comparison boolean on normal exit. Nil time raises. Withdraw on definition, visibility, API, schema, saved or unsaved contract changes."}}
    end
  end
  raise if File.exist?(out+".json")
  File.write(out+".json",JSON.generate({status:"interface only, never add to denominator or project duplicate methods",proofs:shadow}))
end
