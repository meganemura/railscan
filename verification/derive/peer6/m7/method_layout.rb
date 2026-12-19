def compatible(src,dst)
  return false unless src.overloads.one? && dst.overloads.one? && !src.overloading? && !dst.overloading?
  a,b=[src,dst].map{|m|branches(m).first}
  return false if a.match?(/\b(self|instance|class)\b/) || a.start_with?("[")
  # Names, order, optionality and block must survive replacement.
  shape=[src,dst].map do |m|
    mt=m.overloads.first.method_type
    t=mt.type
    [t.required_positionals.map(&:name),t.optional_positionals.map(&:name),t.trailing_positionals.map(&:name),
     t.required_keywords.keys,t.optional_keywords.keys,t.rest_positionals&.name,t.rest_keywords&.name,
     !!t.rest_positionals,!!t.rest_keywords,mt.block]
  end
  shape.first==shape.last && slots(dst).all?{|k,x|!x || slots(src)[k]} &&
    (a==b || b.split(" -> ").last=="untyped")
end
