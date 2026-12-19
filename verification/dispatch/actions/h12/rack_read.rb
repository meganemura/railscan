require "sigfactory"
require "sigfactory/scarp_project"
dir=File.expand_path(ARGV.fetch(0))
m=JSON.parse(File.read(dir+"/matrix.json"))
[Sigfactory::Project,Sigfactory::ScarpProject].each do |k|
 [true,false].each do |before|
 project=k.new(dir)
 project.reading([])
 project.define_singleton_method(:partial_result?){|*|false} if before
 rows=project.results
 p [k.name,before,rows.map(&:body).tally,rows.select{|r|r.body!="untyped"}.map{|r|r.owner}.take(5)]
 end
end
