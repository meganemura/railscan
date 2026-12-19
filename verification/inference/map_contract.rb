# frozen_string_literal: true
require "rbs"
require "prism"
require "digest"

# Conditional on standard Array#map and stable dispatch to the core method.
class MapContract
  def initialize
    env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
    @classes = env.class_decls.keys.to_h { [_1.to_s,_1] }
    @builder = RBS::DefinitionBuilder.new(env:)
  end

  def contract(owner,name)
    key = @classes[owner] or return
    method = @builder.build_instance(key).methods[name] or return
    signatures = method.method_types
    return unless signatures.all? { RBS::Types::Function === _1.type }
    applicable = signatures.select do |sig|
      f = sig.type
      f.required_positionals.empty? && f.trailing_positionals.empty? &&
        f.required_keywords.empty? && !sig.block&.required
    end
    return unless applicable.one?
    sig = applicable.first
    return unless sig.type_params.empty? && sig.type.return_type.to_s.match?(/\A::\w+\z/)
    {owner:,name:,rbs:RBS::VERSION,overloads:signatures.map(&:to_s),result:sig.type.return_type.to_s}
  end

  def projection(block)
    if Prism::BlockArgumentNode === block && Prism::SymbolNode === block.expression
      return [block.expression.unescaped.to_sym,block.expression.location.start_offset,:symbol]
    end
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
    send = block.body.body.first
    return unless Prism::CallNode === send && !send.arguments && !send.block && !send.safe_navigation? &&
      Prism::LocalVariableReadNode === send.receiver
    if Prism::NumberedParametersNode === block.parameters
      return unless block.parameters.maximum == 1 && send.receiver.name == :_1
      return [send.name,send.location.start_offset,:numbered]
    end
    return unless Prism::BlockParametersNode === block.parameters
    params = block.parameters.parameters
    return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds
    param = params.requireds.first
    return unless Prism::RequiredParameterNode === param && send.receiver.name == param.name
    [send.name,send.location.start_offset,:named]
  end

  # Do not treat a missing target or a second same-line candidate as a
  # matching dispatch. Symbol#to_proc has no explicit send in the AST.
  def supported?(proof,calls,line_offset)
    map = calls.select { _1[:line] == proof[:line]+line_offset && _1[:name] == "map" }
    return false unless map.size == 1 && map.first[:kind] == "typed" && map.first[:reached] == ["::Array#map"]
    return true if proof[:syntax] == :symbol
    sends = calls.select { _1[:line] == proof[:send_line]+line_offset && _1[:name] == proof[:name].to_s }
    sends.size == 1 && sends.first[:kind] == "typed" && sends.first[:reached] == ["#{proof[:owner]}##{proof[:name]}"]
  end

  def derive(source,bodies)
    host = Prism.parse(source).value.statements.body.first
    proofs = {}
    host.body.body.grep(Prism::DefNode).each do |fn|
      next unless Prism::StatementsNode === fn.body && fn.body.body.one?
      call = fn.body.body.first
      next unless Prism::CallNode === call && call.name == :map && !call.arguments && !call.safe_navigation?
      selector = projection(call.block) or next
      name,at,syntax = selector
      recv = call.receiver
      array = Prism::ArrayNode === recv
      inputs = array ? recv.elements : [recv]
      next unless inputs.all? { Prism::CallNode === _1 && !_1.receiver && !_1.arguments && !_1.block }
      deps = inputs.map { _1.name.to_s }
      types = deps.map { bodies[_1] }.uniq
      next unless types.size == 1 && types.first
      item = array ? types.first : types.first[/\A::Array\[(::\w+)\]\z/,1]
      next unless item&.match?(/\A::\w+\z/)
      proof = contract(item,name) or next
      proofs[fn.name.to_s] = proof.merge(deps:,item:,at:,syntax:,line:call.location.start_line,
        send_line:source.byteslice(0,at).count("\n")+1,
        source:Digest::SHA256.hexdigest(source),type:"::Array[#{proof[:result]}]")
    end
    proofs
  end
end
