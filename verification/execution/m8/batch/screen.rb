require "steep"
require "sigfactory/workspace"
include Sigfactory
%w[lb wb].each do |id|
 sources=Dir["../gate/data/#{id}/{app,lib,test,spec}/**/*.rb"]
 raise if sources.empty?
 aliases=[]
 defs=Hash.new(0)
 sources.each do |file|
  src=File.read(file)
  aliases.concat(Outline.aliases(src))
  tree=Prism.parse(src)
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
   defs[n.name]+=1 if n.is_a?(Prism::DefNode)
   false
  end
 end
 conflicts=aliases.group_by{_1.first(3)}.count{|_,xs|xs.map(&:last).uniq.size>1}
 p [id,sources.size,defs[:to_param],defs[:perform],aliases.size,conflicts]
end
