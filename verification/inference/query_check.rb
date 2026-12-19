# frozen_string_literal: true
require "json"
before,after = JSON.parse(File.read(ARGV.fetch(0)))
raise unless after["lost"].empty? && after["entries"] == before["entries"]
def rows(report)
  report["calls"].zip(report["expressions"]).to_h { |call,v| [call.first,v] }
end
prior = rows(before)
fresh = rows(after)
raise unless prior.size == before["calls"].size && prior.keys == fresh.keys
prior.each do |key,(grade,type,*)|
  next unless grade == "specified"
  now = fresh.fetch(key)[1]
  next if type == now
  raise [key,type,now].inspect unless key.last == "where" && now.split(" & ").include?(type)
end
answers = fresh.filter_map do |(file,start,_,name),(_,type,*)|
  line = start.fetch("line")
  if file.end_with?("/revenue.rb") && name == "forward"
    raise type unless {11=>/\A::Money\z/,15=>/\A::Hash\[.*::Money\]\z/,19=>/\AT\z/}.fetch(line).match?(type)
    type
  elsif file.end_with?("/aggregate_examples.rb") && %w[count sum maximum].include?(name)
    if line >= 19
      raise type unless {19=>/^::Customer::Id$/,20=>/^::Integer$/,21=>/TimeWithZone.*nil/,22=>/^::Integer$/,
                         23=>/^::Hash.*Integer/,24=>/^::Hash.*Integer/,25=>/^::Hash.*TimeWithZone.*nil/,26=>/^::Hash.*Customer::Id/}.fetch(line).match?(type)
      next type
    end
    raise type unless {3=>/^::Hash/,4=>/^::Integer$/,5=>/^::Hash/,6=>/^::Money$/,7=>/^::Hash/,8=>/Money.*nil/,
                       9=>/^untyped$/,11=>/^::Hash/,13=>/^::Integer$/,14=>/^untyped$/}.fetch(line).match?(type)
    type
  end
end
raise unless answers.length == (ENV["EXTENDED"] == "1" ? 21 : 13)
p answers
