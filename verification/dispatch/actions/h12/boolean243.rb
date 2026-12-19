require "sigfactory"
require "sigfactory/scarp_project"
require "json"
root,report=ARGV
files=JSON.parse(File.read("#{root}/#{report}.json"))["files"].select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f]}
pjt=Sigfactory::ScarpProject.new(root)
pjt.instance_variable_set(:@files,files)
pjt.instance_variable_set(:@with_results,true)
pjt.instance_variable_set(:@trees,{})
pjt.instance_variable_set(:@templates,{})
rows=%w[0 1].map do |flag|
  ENV["SIGFACTORY_BOOLEAN_EXITS"]=flag
  pjt.results.to_h{|r|[[r.path,r.line,r.owner,r.name],[r.body,r.returns]]}
end
a,b=rows
diff=b.select{|k,v|a[k]!=v}
p [a.size,b.size,diff.size]
diff.each{|k,v|p [k,a[k],v]}
