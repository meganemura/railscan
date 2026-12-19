require "prism"

module SearchValues
  def self.apply(sig,source,hold)
    calls=[]
    Prism.parse(source).value.breadth_first_search do |n|
      calls << n if Prism::CallNode===n && n.name==:invalid
      false
    end
    raise unless calls.size==8 && calls.all?{|n|!n.receiver && n.arguments.arguments.map(&:class)==[Prism::StringNode]}
    scalar=sig.lines.grep(/def q:/).fetch(0).split(" -> ").last.strip
    rows={
      "invalid_because"=>["::String?",%w[closed_invalid ordinary_writes]],
      "strip_operators"=>["::String",%w[string_to_s string_gsub string_strip]],
      "strip_short_terms"=>["::String",%w[string_to_s string_strip string_split array_filter array_join]],
      "title_shortword?"=>["bool",%w[symbol_keys standard_equality]],
      "to_param"=>["{ q: #{scalar}, what: W, order: O, page: ::Integer }",%w[completed_new stable_what stable_order scalar_q integer_page ordinary_writes]]
    }.map do |name,(type,needs)|
      needs+=%w[normal_dispatch]
      active=(hold & (needs+[name])).empty?
      old=sig.lines.grep(/def #{Regexp.escape(name)}: .* -> untyped$/)
      raise name unless old.one?
      sig=sig.sub(old.first,old.first.sub(/untyped$/ ,type)) if active
      {name:,type:,needs:,active:,origins:name=="invalid_because" ? calls.map{|n|n.location.start_line} : []}
    end
    [sig,rows]
  end
end
