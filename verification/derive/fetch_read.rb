require "rbs"
require "open3"
require_relative "bridge133"
source,rbs,out=ARGV
rows=Bridge133.inventory(source)
members=RBS::Parser.parse_signature(File.read(rbs)).last.select { _1.name.to_s=="::Story" }.flat_map(&:members)
nullable=["::String","nil"]
writes={url:nullable,title:nullable}
decode=lambda do |ty|
  next unless RBS::Types::Record===ty && ty.fields.keys.sort==[:title,:url] && ty.optional_fields.empty?
  ty.fields.transform_values { |v| (RBS::Types::Union===v ? v.types : [v]).map(&:to_s) }
end
raise if decode.call(RBS::Parser.parse_type("{ url: ::String | nil, ?title: ::String | nil }"))
pairs=[]
%w[fetched_attributes fetched_attributes_html fetched_attributes_pdf].each do |name|
  defs=rows.select { _1[:key]==["::Story","instance",name] }
  raise unless defs.one?
  body=defs.first[:node].slice
  sites=body.lines.map(&:strip).grep(/\A@fetched_attributes(?:\[:\w+\])? = /)
  expected=case name
  when "fetched_attributes"
    raise unless body.match?(/@fetched_attributes = \{\s+url: url,\s+title: ""\s+\}/)
    ["@fetched_attributes = {"]
  when "fetched_attributes_html"
    ["@fetched_attributes[:title] = title","@fetched_attributes[:url] = cu if valid_canonical_uri?(cu)"]
  else
    raise unless body.include?("title = pdf.info[:Title]")
    ["@fetched_attributes[:title] = title"]
  end
  raise unless sites==expected
  methods=members.grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name }
  raise unless methods.one?
  m=methods.first
  raise unless m.kind==:instance && m.overloads.one?
  sig=m.overloads.first.method_type
  raise unless sig.type.param_to_s.empty? && !sig.block
  decoded=decode.call(sig.type.return_type)
  raise unless decoded
  pairs << [writes,decoded]
end
negative=pairs.flat_map do |w,d|
  d.flat_map { |key,ts| ts.map { |t| [w,d.merge(key=>ts-[t])] } } +
    [[w.merge(title:w[:title]+["::Integer"]),d]]
end
File.write(out,JSON.generate(pairs+negative))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/FetchRecord.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*pairs.size+[false]*negative.size
p [pairs.size,negative.size]
