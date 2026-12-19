require "sigfactory"
require "sigfactory/scarp_project"
files=JSON.parse(File.read("../dispatch-scarp/tmp/allbool-baseline-on.json"))["files"].select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f]}
[true,false].each do |baseline|
 pjt=Sigfactory::ScarpProject.new(File.expand_path("../dispatch1526/tmp/allbool"))
 pjt.instance_variable_set(:@files,files)
 pjt.instance_variable_set(:@with_results,true)
 pjt.instance_variable_set(:@trees,{})
 pjt.define_singleton_method(:partial_result?){|*|false} if baseline
 rows=pjt.results
 puts [baseline,rows.size,rows.count{|r|r.body=="untyped"}].inspect
 File.write("tmp/#{baseline}.json",JSON.pretty_generate(rows.map(&:to_h)))
end
