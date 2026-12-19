require "json"
require "prism"
def walk(node,&block)
  yield node
  node.compact_child_nodes.each{|c|walk(c,&block)}
end
%w[allbool check1764].each do |app|
  files=JSON.parse(File.read("../dispatch-scarp/tmp/#{app}-baseline-on.json")).fetch("files").select{|f|f["kind"]=="ruby"}
  methods=0
  guards=0
  candidates=[]
  files.each do |file|
    path=file.fetch("path")
    tree=Prism.parse_file("tmp/#{app}/#{path}")
    raise path unless tree.success?
    walk(tree.value) do |node|
      next unless Prism::DefNode===node
      methods+=1
      next unless Prism::StatementsNode===node.body
      statements=node.body.body
      grouped=statements.each_index.select do |i|
        arm=statements[i]
        (Prism::IfNode===arm || Prism::UnlessNode===arm) && Prism::LocalVariableReadNode===arm.predicate
      end.group_by{|i|statements[i].predicate.name}
      grouped.each do |name,indices|
        guards+=indices.size
        indices.combination(2) do |i,j|
          writes=statements[(i+1)...j].select{|s|Prism::LocalVariableWriteNode===s && s.name==name}
          candidates<<[path,node.name,name,writes.map{|w|w.value.type}]
        end
      end
    end
  end
  p [app,files.size,methods,guards,candidates.size,candidates.reject{|c|c.last.empty?}]
end
