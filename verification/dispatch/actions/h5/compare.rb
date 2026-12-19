require "json"
left,right=ARGV.map{|path|JSON.parse(File.read(path))}
raise unless left.keys.sort==right.keys.sort
left.each do |key,before|
  after=right.fetch(key)
  raise unless before.size==after.size
  delta=before.zip(after).reject{|x,y|x==y}
  p [key,before.size,delta.size]
  p delta.first if delta.any?
end
