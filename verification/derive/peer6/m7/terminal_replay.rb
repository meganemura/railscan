require "prism"
require "open3"
require "digest"
path="#{__dir__}/terminal_fixture.rb"
src=File.read(path)
raise unless Digest::SHA256.hexdigest(src)=="932a3cb29a34ed2a304742868c24d55446d964595a8a9eaf5fb8b46524ea6db5"
tree=Prism.parse(src)
raise unless tree.success?
defs=tree.value.statements.body.first.body.body
shapes=defs.map do |d|
  nodes=[d.body]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
  next "x:x:hold" unless nodes.all?{|n|%i[statements_node local_variable_write_node local_variable_read_node integer_node array_node if_node else_node].include?(n.type)}
  w,r=d.body.body.last(2)
  next "x:x:hold" unless Prism::LocalVariableWriteNode===w && Prism::LocalVariableReadNode===r
  v=w.value
  k=if Prism::IntegerNode===v
    "int"
  elsif Prism::ArrayNode===v && !v.elements.empty? && v.elements.all?{|n|Prism::IntegerNode===n}
    "ints"
  else
    "hold"
  end
  "#{w.name}:#{r.name}:#{k}"
end
log,status=Open3.capture2e("lean","--run","#{__dir__}/Terminal321.lean",*shapes)
raise log unless status.success?
answers=log.lines.last(defs.size).map(&:strip)
raise unless answers==%w[::Array[::Integer] hold hold hold ::Integer hold]
require_relative "terminal_fixture"
[false,nil,1,"text",[],[false]].each do |x|
  raise unless Hidden.new.direct(x)==[1] && Hidden.new.nested(x)==2
end
p defs.map(&:name).zip(answers)
