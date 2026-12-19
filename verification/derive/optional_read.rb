require "rbs"
require "open3"
require_relative "bridge133"
root,rbs,out=ARGV
members=RBS::Parser.parse_signature(File.read(rbs)).last.select { _1.name.to_s=="::FlaggedCommenters" }.flat_map(&:members)
ms=members.grep(RBS::AST::Members::MethodDefinition).select { _1.name==:initialize }
raise unless ms.one? && ms.first.kind==:instance && ms.first.visibility==:private && ms.first.overloads.one?
sig=ms.first.overloads.first.method_type
f=sig.type
raise if sig.block || f.has_keyword? || f.rest_positionals || !f.trailing_positionals.empty?
raise unless f.required_positionals.one? && f.optional_positionals.one? && f.return_type.to_s=="void"
decode=->(t) { (RBS::Types::Union===t ? t.types : [t]).map(&:to_s) }
d={first:decode.call(f.required_positionals.first.type),second:decode.call(f.optional_positionals.first.type),optional:true}
duration="::ActiveSupport::Duration"
defs=Bridge133.inventory(root).select { _1[:key]==["::FlaggedCommenters","instance","initialize"] }
raise unless defs.one? && defs.first[:node].parameters.optionals.first.value.slice=="30.minutes"
cases=[]
Dir.glob("#{root}/app/**/*.{rb,erb}").sort.each do |file|
  File.read(file).scan(/FlaggedCommenters\.new\(([^)]*)\)/).each do |match|
    args=match.first.split(/,\s*/)
    first=case args.first
    when "params[:period]" then ["::String","nil"]
    when "interval[:param]","@interval[:param]",'"90d"',"'1m'" then ["::String"]
    else raise args.inspect
    end
    raise unless args.size==1 || args.drop(1)==["1.day"]
    cases << [d,{first:first,supplied:args[1] && duration},duration]
  end
end
raise unless cases.size==5
bad=cases.flat_map do |_,s,default|
  xs=[[d.merge(second:[]),s,default],[d.merge(first:[]),s,default]]
  xs << [d.merge(first:["::String"]),s,default] if s[:first].include?("nil")
  unless s[:supplied]
    xs << [d.merge(optional:false),s,default] << [d,s,"::Integer"]
  end
  xs
end
File.write(out,JSON.generate((cases+bad).map { |a,b,c| [a,[b,c]] }))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/OptionalCall.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*cases.size+[false]*bad.size
p [cases.size,bad.size]
