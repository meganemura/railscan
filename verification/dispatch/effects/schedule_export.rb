require_relative "callback"
puts "import Reach"
rows = JSON.parse(File.read(ARGV.fetch(0)))
rows.each do |i,k,src,p|
  # Check the witness against regenerated transitions before exporting.
  raise unless JSON.parse(JSON.generate(Callback.analyze(src,closed:true))) == p
  next if p.fetch("states").size > 64
  edges = p.fetch("edges").map { |a,_,b| "(#{b},[#{a}])" }
  ranks = p.fetch("ranks").map { |a,r| "(#{a},#{r})" }
  rules = "[(0,[]),#{edges.join(',')}]"
  puts "-- prior #{i}/#{k}"
  puts "example : Flow.check #{rules} [#{ranks.join(',')}] = true := by decide +kernel"
  puts "example : Flow.check #{rules} [#{ranks.drop(1).join(',')}] = false := by decide +kernel"
end
