require "set"
require "json"
# The two nil tests constrain the pair even when update returns nil.
def routed(editors,readers,result)
  return if editors.nil? != readers.nil?
  [editors,readers] if result && editors
end
[nil,[],[1]].repeated_permutation(2) do |a,b|
  [nil,false,true].each do |result|
    actual=routed(a,b,result)
    raise unless actual==(a && b && result ? [a,b] : nil)
  end
end
[[],[1],[nil],[1,nil]].product([[],[2]]).each do |a,b|
  union=Set.new(a)+Set.new(b)
  raise unless union==Set.new(a+b)
  rows=union.collect { |id| {id:id,level: :role} }
  raise unless rows.all? { |row| row[:id].nil? || Integer===row[:id] }
end
raise unless Set.new([nil]).include?(nil)
ARGV.each do |path|
  report=JSON.parse(File.read(path))
  raise unless report.fetch("errors_added").empty? && report.fetch("errors_removed").empty?
  raise unless report.fetch("drift").map { |site,_,_| site.last }.sort==%w[+ collect new]
end
