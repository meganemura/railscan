# frozen_string_literal: true
require_relative "format_proof"

module FinderShape
  module_function

  def candidate(fn)
    return if fn.receiver || fn.parameters || !(Prism::StatementsNode === fn.body) || !fn.body.body.one?
    write = fn.body.body.first
    return unless Prism::InstanceVariableWriteNode === write
    call = write.value
    return unless Prism::CallNode === call && call.name == :find && !call.block && !call.safe_navigation?
    args = call.arguments&.arguments
    return unless args&.one? && !%i[splat_node forwarding_arguments_node keyword_hash_node].include?(args.first.type)
    return if call.breadth_first_search { |n| %i[return_node break_node yield_node block_node].include?(n.type) }
    root = call.receiver
    if Prism::CallNode === root
      return if root.arguments || root.block || root.safe_navigation?
      scope = root.name
      root = root.receiver
    end
    return unless root && /\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(root.slice)
    {model:"::"+root.slice.delete_prefix("::"),scope:,field:write.name,line:write.location.start_line,
     source:Digest::SHA256.hexdigest(fn.slice)}
  end

  def unary?(method)
    t = method.type
    return true unless RBS::Types::Function === t
    min = t.required_positionals.size + t.trailing_positionals.size
    !method.block&.required && t.required_keywords.empty? && min <= 1 &&
      (t.rest_positionals || min + t.optional_positionals.size >= 1)
  end

  def summary(builder,site,index=nil)
    model = site.fetch(:model)
    definition = builder.build_singleton(RBS::TypeName.parse(model))
    scope = site[:scope]
    evidence = []
    if scope
      defs = definition.methods.fetch(scope).defs
      return if defs.empty?
      expected = model + "::ActiveRecord_Relation"
      unless defs.all? { _1.type.type.return_type.to_s == expected }
        return unless index && (context = RelationContext.infer(definition,scope,expected,index))
      end
      evidence.concat(defs)
      definition = builder.build_instance(RBS::TypeName.parse(expected))
    end
    defs = definition.methods.fetch(:find).defs
    evidence.concat(defs)
    results = defs.select { unary?(_1.type) }.map { _1.type.type.return_type.to_s }.uniq.sort
    return unless results == [model,"::Array[#{model}]"].sort
    {status: :conditional, result:"(#{results.join(' | ')})",site:,context:,
     contracts:evidence.map { |d| [d.defined_in.to_s,d.type.to_s,Digest::SHA256.hexdigest(d.member.location.buffer.content)] },
     premises:"standard Active Record find on single primary key, lexical constants resolved as recorded, normal return for external IDs is one record or an array regardless of coercion, no override"}
  rescue KeyError,RBS::BaseError
    nil
  end
end
