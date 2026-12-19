require "rbs"
require "set"

# Compare only outer union notation. Never expand aliases or distribute
# through constructors. Matching syntax still requires independent evidence.
module WBUnion
  module_function

  def members(type)
    case type
    when RBS::Types::Union
      type.types.flat_map { |t| members(t) }
    when RBS::Types::Optional
      members(type.type) + [:nil]
    when RBS::Types::Bases::Nil
      [:nil]
    else
      [type]
    end
  end

  def compare(a, b)
    return "same_text" if a == b
    left, right = [a, b].map do |text|
      members(RBS::Parser.parse_type(text, require_eof: true)).to_set
    end
    return "same_union" if left == right
    return "nil_delta" if (left ^ right) == Set[:nil]
    "review"
  rescue RBS::ParsingError
    "unparsed"
  end
end
