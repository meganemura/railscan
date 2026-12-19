require "json"
require "rbs"
# Review only the three known document-valued conversion sites.
before,other,after,peer=ARGV.map { JSON.parse(File.read(_1)) }
def conversions(delta)
  delta.fetch("drift").filter_map do |site,old,new_type|
    next unless new_type["method_decls"]==["::Kernel#Array"]
    raise unless old["return_type"]=="[]"
    result=RBS::Parser.parse_type(new_type.fetch("return_type"))
    raise unless RBS::Types::Tuple===result && result.types.size==1
    site
  end
end
sites=conversions(before)
raise unless sites==conversions(other) && sites.map { _1[1]["line"] }.sort==[171,177,191]
samples=[nil,false,"a",[],[1],[1,2],{},{"a"=>1,"b"=>2}]
lengths=samples.map { Array(_1).length }.uniq.sort
raise unless lengths==[0,1,2]
[after,peer].each do |delta|
  %w[missing added held drift errors_added errors_removed].each { |key| raise unless delta.fetch(key).empty? }
end
gains=after.fetch("gains")
raise unless gains.uniq.size==8 && gains.sort_by(&:to_s)==peer.fetch("gains").sort_by(&:to_s)
raise unless gains.all? { |file,start,_,_| file==sites.first.first && (200..208).cover?(start["line"]) }
puts JSON.generate(withdrawn:sites,possible_lengths_sample:lengths,retained:gains,
  unknown:"existing empty tuple inference unchanged and not justified",verified:false,rename:false)
