require "json"
base,full,none,*partial=ARGV
rules=JSON.parse(File.read(full+".json")).fetch("rules")
raise unless partial.size==rules.size
rules.each_with_index do |(_,rule),index|
  read=->(dir){File.read(dir+"/"+rule.first+".rbs")}
  raise unless read[base]==read[none] && read[base]!=read[full]
  partial.each_with_index do |dir,i|
    raise unless read[dir]==read[i==index ? base : full]
  end
end
module Batch
  def collect_batch(tail)
    [self,*tail]
  end
end
item=Class.new { include Batch }
other=Class.new { include Batch }
tail=[item.new]
[item.new,other.new].each do |receiver|
  batch=receiver.collect_batch(tail)
  raise unless batch.first.equal?(receiver) && batch.last.equal?(tail.first)
  raise unless batch.all? { |x| x.is_a?(item) } == receiver.is_a?(item)
end
