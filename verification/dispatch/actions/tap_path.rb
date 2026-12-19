require "prism"

module TapPath
  module_function
  def prove(method,field,producer)
    return unless Prism::DefNode === method && method.name == :generate!
    return unless Prism::StatementsNode === method.body && method.body.body.size == 2
    bind,tap = method.body.body
    return unless Prism::LocalVariableWriteNode === bind && bind.name.to_s == field
    source = bind.value
    return unless Prism::CallNode === source && source.slice == producer && !source.block
    return unless Prism::CallNode === tap && tap.name == :tap && !tap.arguments
    create = tap.receiver
    return unless Prism::CallNode === create && create.name == :create! && !create.receiver && !create.block
    args = create.arguments&.arguments
    return unless args&.one? && Prism::KeywordHashNode === args.first
    return if create.breadth_first_search { |n| n.type.to_s.match?(/write|target|block_node|def_node/) }
    block = tap.block
    return unless Prism::BlockNode === block && Prism::ItParametersNode === block.parameters
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    writer = block.body.body.first
    return unless Prism::CallNode === writer && writer.name.to_s == field+"=" &&
      Prism::ItLocalVariableReadNode === writer.receiver && !writer.block
    values = writer.arguments&.arguments
    return unless values&.one? && Prism::LocalVariableReadNode === values.first &&
      values.first.name == bind.name && values.first.depth == 1
    [bind,create,tap,writer].map { _1.location.start_line }
  end
end

if __FILE__ == $0
  expr = "x = G.make; create!(name: x).tap { it.x = x }"
  cases = [expr, expr.sub("create!", "other.create!"),expr.sub("it.x","other.x"),
    expr.sub("tap","then"),expr.sub("name: x","name: (x = nil)"),
    expr.sub("it.x","|it| it.x"),expr.sub("it.x","x = nil; it.x"),
    expr.sub("G.make","G.fake"),expr.sub("name: x","[x]"),expr.sub("= x }","= nil }")]
  cases.each_with_index do |body,i|
    parsed = Prism.parse("def generate!; #{body}; end")
    raise unless parsed.success?
    hit = TapPath.prove(parsed.value.statements.body.first,"x","G.make")
    raise i.to_s unless !!hit == i.zero?
  end
  p cases.size
end
