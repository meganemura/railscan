# Restrict the input profile, not all public requests. The two params reads
# must agree and the receiver is just an ivar read. The writer may raise.
module ScalarQuery
  def visit(n)
    if Prism::IfNode === n && !n.subsequent && n.statements && n.statements.body[0...-1].all? { Prism::InstanceVariableWriteNode === _1 && Prism::StringNode === _1.value }
      pred = n.predicate
      assign = n.statements.body.last
      if Prism::CallNode === pred && pred.slice.match?(/\Aparams\[:[a-z_]\w*\]\z/) &&
         Prism::CallNode === assign && assign.attribute_write? && !assign.safe_navigation? &&
         Prism::InstanceVariableReadNode === assign.receiver && assign.arguments.arguments.one? &&
         assign.arguments.arguments.first.slice == pred.slice && !assign.block
        key = pred.arguments.arguments.first.unescaped
        token = "scalar-query/#{key}"
        @trace << [token,pred.location.start_offset,assign.location.start_offset]
        return value(n,"nil",[token]) | value(assign,"::String",[token,"setter yields assigned RHS"])
      end
    end
    super
  end
end
