# frozen_string_literal: true
require "json"
require "digest"
require "prism"
require "rbs"

module BlockInstantiation
  module_function
  def summarize(t,receiver)
    return unless t.block
    block = t.block.type
    return unless block.required_positionals.one?
    arg = block.required_positionals.first.type
    return unless RBS::Types::ClassInstance === arg
    result = t.type.return_type
    if RBS::Types::Variable === result
      return unless block.return_type==result && t.type_params.map(&:name)==[result.name]
      return if t.type.update(return_type:RBS::Parser.parse_type("void")).free_variables.include?(result.name)
      mode = "identity"
    elsif RBS::Types::ClassInstance === result && result.free_variables.empty? && RBS::Types::Bases::Void === block.return_type
      mode = "constant"
    else
      return
    end
    {receiver:,yields:arg.to_s.delete_prefix("::"),mode:,result:result.to_s.delete_prefix("::"),signature:t.to_s}
  end

  def instantiate(entries,terminal)
    return unless entries.any? && entries.all?
    return unless entries.each_cons(2).all? { |a,b| a[:yields]==b[:receiver] }
    exits = []
    entries.reverse_each do |entry|
      terminal = entry[:result] if entry[:mode]=="constant"
      return unless terminal
      exits.unshift(terminal)
    end
    exits
  end

  def production(file,chain)
    net = RBS::Parser.parse_signature(File.read(file)).last.find { _1.respond_to?(:name) && _1.name.to_s=="Net" }
    owner = "Net::HTTP"
    chain.each_with_index.map do |name,i|
      cls = net.members.grep(RBS::AST::Declarations::Class).find { "Net::"+_1.name.to_s==owner }
      m = cls.members.grep(RBS::AST::Members::MethodDefinition).find { _1.kind==(i.zero? ? :singleton : :instance) && _1.name==name }
      choices = m.overloads.map(&:method_type).select(&:block)
      return unless choices.one?
      entry = summarize(choices.first,owner) or return
      owner = entry[:yields]
      entry
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,ledger,cut,root,out = ARGV
  data = JSON.parse(File.read(ledger))
  report = JSON.parse(File.read(cut))
  raise unless report["boot"]==data["boot"] && report["groups"].one?
  group = report["groups"].first
  path = group["path"]
  source = File.read(File.join(app,path))
  raise unless data["factory_scan"][path]==Digest::SHA256.hexdigest(source)
  n = Prism.parse(source).value.breadth_first_search { |x| Prism::CallNode === x && x.location.end_offset==group["witness"]["block_end"] }
  nodes = [n]
  nodes.each do |node|
    fn = node.block
    raise unless Prism::BlockNode === fn && fn.parameters.parameters.requireds.one?
    var = fn.parameters.parameters.requireds.first.name
    nxt = fn.body.body.last
    break unless Prism::CallNode === nxt && Prism::BlockNode === nxt.block && Prism::LocalVariableReadNode === nxt.receiver && nxt.receiver.name==var
    nodes << nxt
  end
  raise unless nodes.size==3
  path_rbs = Gem::Specification.find_by_name("rbs").full_gem_path+"/stdlib/net-http/0/net-http.rbs"
  standard = BlockInstantiation.production(path_rbs,nodes.map(&:name)) or raise
  standard_exit = BlockInstantiation.instantiate(standard,nil) or raise
  declarations = group["witness"]["call"]["method_decls"]
  raise unless declarations.size==2 && declarations.include?("::#{standard.first[:receiver]}.#{nodes.first.name}")
  adapter = declarations.find { _1.include?("#") }.split("#").first
  entries = nodes.take(2).map do |node|
    name = adapter.delete_prefix("::")
    key = [name,"instance",node.name.to_s]
    prior = data["evidence"].find { _1["key"]==key } or raise
    file = name.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
    raise unless File.readlines(File.join(root,file),chomp:true).include?(prior["after"])
    mt = RBS::Parser.parse_method_type(prior["after"].split(": ",2).last)
    e = BlockInstantiation.summarize(mt,name) or raise
    adapter = e[:yields]
    e
  end
  result = {boot:data["boot"],cut:Digest::SHA256.file(cut).hexdigest,source:data["factory_scan"][path],
    library:Digest::SHA256.file(path_rbs).hexdigest,spans:nodes.map { [_1.name,_1.location.start_offset,_1.location.end_offset] },
    standard:,standard_exit:,entries:,pending:adapter+"#"+nodes.last.name.to_s,
    assumptions:"Only normal exits of selected block contracts; input obligations, full dispatch and nonlocal flow remain independent. No projection. Invalidate on provider, signature, source, receiver or exit change."}
  p result.values_at(:standard_exit,:pending)
  File.write(out,JSON.generate(result))
end
