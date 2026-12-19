require_relative "forward_catalog"
path,root,out = ARGV
exits = JSON.parse(pin(path,"0f2699407511a83840d28c7923c5a1ca5e7d6833dbde7d8a745350ab1acdb9a0"))
rows = JSON.parse(pin("#{root}/view.json","0b8b6061f5509d1cb710b4c7e9469bfa8ab8438a97b55927dabe7be6129ba7c7"))
cases = exits.map do |key,_,ops,catches|
  raise unless catches.zero?
  types = rows.select{|r|r["key"]==key}.map{|r|RBS::Parser.parse_method_type(r["provider"]).type.return_type.to_s}.uniq
  raise unless types.one?
  t = types.first
  allowed = case t.delete_suffix("?")
  when "::String" then %w[text safe]
  when "::ActiveSupport::SafeBuffer" then %w[safe]
  when "bool" then %w[bool]
  else raise t
  end
  allowed << "nil" if t.end_with?("?")
  bounds = ops.map do |op|
    case op
    when "nil" then %w[nil]
    when "unknown","local" then []
    when "sanitize","sanitize_content" then %w[safe nil]
    when "join","to_sentence","to_s","unescapeHTML","render","pluralize" then %w[text safe]
    when "button","house_md_toolbar","label","house_md","style","div","button_to","ol",
         "link_to","form_with","image_tag","li","nav","dl","span" then %w[safe]
    else raise op
    end
  end
  {allowed:,bounds:}
end
narrow = cases.map{|r|r.merge(allowed:r[:allowed]-["nil"])}
File.write(out,JSON.generate(cases+narrow))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/ExitBounds.lean",out)
raise log unless ok.success?
JSON.parse(log.lines.last).each_slice(34) do |mask|
  p [mask.count(true),exits.zip(mask).reject(&:last).map{|r,_|r.first}]
end
