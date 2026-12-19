# frozen_string_literal: true
require_relative "flag_flow"
require_relative "identity_exit"

module FlagContext
  module_function

  def argument(arg,flow,columns,dispatch)
    actual = flow[:after]
    projection = nil
    if Prism::CallNode === arg
      return if arg.block || arg.arguments || arg.safe_navigation?
      return unless columns && "::#{columns.fetch("name")}" == actual
      fields = columns.fetch("attributes").select { _1["name"] == arg.name.to_s }
      return unless fields.one?
      field = fields.first
      return unless field["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
      actual = field["reads"]
      return unless actual&.match?(/\A::(?:Integer|String)\??\z/)
      # No P-SAVED premise: dirty objects may contain nil even for NOT NULL.
      actual += "?" unless actual.end_with?("?")
      site = arg.message_loc.start_offset
      return unless dispatch[site] == [["#{columns.fetch('name')}::GeneratedAttributeMethods",arg.name]]
      projection = {site:,field:field.dup,owner:dispatch[site]}
      arg = arg.receiver
    end
    return unless IdentityExit.same?(arg,flow[:local]) && flow[:uses].include?(arg.location.start_offset)
    [actual,projection]
  end

  def fallback(fn)
    args = fn.parameters&.compact_child_nodes
    return unless args&.size == 2 && args.all? { Prism::RequiredParameterNode === _1 }
    first,second = args.map(&:name)
    return if first == second || !(Prism::StatementsNode === fn.body) || fn.body.body.size != 2
    guard,last = fn.body.body
    return unless IdentityExit.same?(last,first)
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
    test = guard.predicate
    return unless Prism::CallNode === test && test.name == :nil? && !test.block && !test.arguments && !test.safe_navigation?
    return unless IdentityExit.same?(test.receiver,first)
    ret = guard.statements.body.first
    return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one? && IdentityExit.same?(ret.arguments.arguments.first,second)
    [ret,last].map { [_1.location.start_offset,_1.slice] }
  end

  # Evaluate both operands before selecting a result. An unused fallback
  # still has to dispatch and return normally.
  def operand(node,flow,columns,dispatch,callee)
    return argument(node,flow,columns,dispatch) unless Prism::CallNode === node && !node.receiver
    return unless node.name == callee.name && !node.block && node.arguments&.arguments&.size == 2
    exits = fallback(callee) or return
    at = node.message_loc.start_offset
    digest = Digest::SHA256.hexdigest(callee.slice)
    return unless dispatch[at] == [[callee.name,digest]]
    inputs = node.arguments.arguments.map { operand(_1,flow,columns,dispatch,callee) }
    return if inputs.include?(nil)
    result,_ = join(inputs.map(&:first))
    [result,{at:,digest:,exits:,inputs:}]
  end

  def join(actual)
    left,right = actual.map { RBS::Parser.parse_type(_1) }
    optional = RBS::Types::Optional
    members = [left]
    members = [left.type, optional === right ? right.type : right] if optional === left
    members = members.flat_map { RBS::Types::Union === _1 ? _1.types : [_1] }.uniq(&:to_s)
    base = members.one? ? members.first : RBS::Types::Union.new(types:members,location:nil)
    normal = optional.new(type:base,location:nil).to_s
    [actual.all? { _1.end_with?("?") } ? normal : base.to_s, normal]
  end

  def solve(fn,callee,dispatch,columns:nil,**lookup)
    flow = FlagFlow.derive(fn,**lookup) or return
    guard = fn.body.body[1]
    ret = guard.statements.body.last
    return if ret.arguments
    tail = fn.body.body.last
    return unless Prism::CallNode === tail && !tail.receiver && !tail.block && tail.arguments
    inputs = tail.arguments.arguments.map { operand(_1,flow,columns,dispatch,callee) }
    return if inputs.include?(nil)
    actual,projection = inputs.transpose
    return unless tail.name == callee.name && !callee.receiver && callee.name != :initialize
    digest = Digest::SHA256.hexdigest(callee.slice)
    return unless dispatch[tail.message_loc.start_offset] == [[callee.name,digest]]
    case inputs.size
    when 1
      exits = IdentityExit.exits(callee) or return
      actual,projection = inputs.first
      result = actual
      normal = projection ? actual : flow[:result]
    when 2
      exits = fallback(callee) or return
      result,normal = join(actual)
    else
      return
    end
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return unless nodes.grep(Prism::ReturnNode) == [ret]
    return if nodes.any? { [:rescue_node,:ensure_node,:retry_node,:redo_node].include?(_1.type) }
    # This instantiation is local. The callee's general signature stays polymorphic.
    {flow:,callee:digest,exits:,at:tail.message_loc.start_offset,projection:,input:actual,
      call_result:result,normal:,verified:false,
      requires:"exact dispatch, ordinary nil?, no binding mutation or nonlocal control transfer"}
  end
end
