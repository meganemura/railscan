module StringSequence
  def self.lower(x)
    if Prism::ArrayNode===x && !x.elements.empty? && x.elements.all?{|e|Prism::StringNode===e}
      return {literal:{xs:x.elements.map(&:unescaped)}}
    end
    return unless Prism::CallNode===x && !x.safe_navigation? && !x.block
    if x.name==:to_a && !x.arguments && Prism::ParenthesesNode===x.receiver
      body=x.receiver.body
      return unless Prism::StatementsNode===body && body.body.one?
      span=body.body.first
      return unless Prism::RangeNode===span && !span.exclude_end? &&
        [span.left,span.right].all?{|e|Prism::StringNode===e && e.unescaped.match?(/\A[A-Za-z0-9]\z/)}
      return {range:{lo:span.left.unescaped,hi:span.right.unescaped}}
    end
    return unless [:+,:-].include?(x.name) && x.arguments&.arguments&.one?
    l=lower(x.receiver)
    r=lower(x.arguments.arguments.first)
    return unless l && r
    {(x.name==:+ ? :plus : :minus)=>{l:l,r:r}}
  end
end
