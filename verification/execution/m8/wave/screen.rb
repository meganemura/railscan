require "prism"
%w[lb wb].each do |id|
 paths=Dir[File.join(ENV.fetch("DATA","/workspace/ruby-semantics/tmp"),id,"app/**/*.rb")]
 abort if paths.empty?
 counts=Hash.new(0)
 paths.each do |file|
  ast=Prism.parse_file(file)
  raise file unless ast.success?
  ast.value.breadth_first_search do |n|
   counts[:loops]+=1 if %i[while_node until_node for_node].include?(n.type)
   counts[:breaks]+=1 if n.type==:break_node && n.arguments
   counts[:memo]+=1 if n.type==:instance_variable_or_write_node && n.value.type==:integer_node
   counts[:itself]+=1 if n.type==:call_node && n.name==:itself
   false
  end
 end
 puts [id,paths.size,*counts.values_at(:loops,:breaks,:memo,:itself)].join("\t")
end
