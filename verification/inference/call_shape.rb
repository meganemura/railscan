# frozen_string_literal: true
module CallShape
  module_function

  def shape(fn)
    p = fn.parameters
    return [0,0,[],[]] unless p
    return if p.rest || p.keyword_rest || p.block || !p.posts.empty?
    return unless p.requireds.all? { Prism::RequiredParameterNode === _1 }
    return unless p.optionals.all? { literal?(_1.value) }
    required,optional = p.keywords.partition { Prism::RequiredKeywordParameterNode === _1 }
    return unless optional.all? { Prism::OptionalKeywordParameterNode === _1 && literal?(_1.value) }
    [p.requireds.size,p.optionals.size,required.map(&:name),optional.map(&:name)]
  end

  def literal?(node)
    %i[nil_node true_node false_node string_node integer_node].include?(node.type)
  end

  def arguments(shape)
    req,opt,keywords,optional = shape
    (["untyped"]*req + ["?untyped"]*opt + keywords.map { "#{_1}: untyped" } +
      optional.map { "?#{_1}: untyped" }).join(", ")
  end

  def accepts?(shape,node)
    return false unless shape && !node.block
    req,opt,keywords,optional = shape
    args = node.arguments ? node.arguments.arguments.dup : []
    names = []
    if Prism::KeywordHashNode === args.last
      args.pop.elements.each do |pair|
        return false unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
        names << pair.key.unescaped.to_sym
      end
    end
    args.none? { %i[splat_node forwarding_arguments_node].include?(_1.type) } &&
      args.size.between?(req,req+opt) && names.uniq == names && (keywords-names).empty? &&
      (names-keywords-optional).empty?
  end
end
