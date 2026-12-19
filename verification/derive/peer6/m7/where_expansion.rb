require "prism"
module WhereExpansion
  def self.vanishes?(arg)
    case arg
    when Prism::SplatNode
      v = arg.expression
      Prism::ArrayNode === v && v.elements.all? { |e| Prism::SplatNode === e && vanishes?(e) }
    when Prism::KeywordHashNode
      arg.elements.all? do |kv|
        Prism::AssocSplatNode === kv && Prism::HashNode === kv.value && kv.value.elements.empty?
      end
    else false
    end
  end

  def self.fragments(args)
    args.map do |a|
      case a
      when Prism::SplatNode
        value = a.expression
        Prism::ArrayNode === value && value.elements.any? { |e| !(Prism::SplatNode === e) }
      when Prism::ForwardingArgumentsNode then false
      when Prism::KeywordHashNode then a.elements.any? { |e| Prism::AssocNode === e }
      else true
      end
    end
  end
end
