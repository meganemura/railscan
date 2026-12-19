# frozen_string_literal: true
# Research on the Steep path only. Track which local assignments can
# affect the normal tail. Never drop evaluation, diagnostics or exceptions.
module DeadChoice
  SIMPLE = %i[lvar str int sym true false nil].freeze
  CALL = %i[send kwargs pair].freeze

  def self.reads(node, result)
    return true unless Parser::AST::Node === node
    return false unless SIMPLE.include?(node.type) || CALL.include?(node.type)
    result << node.children.first if node.type == :lvar
    node.children.all? { reads(_1, result) }
  end

  # Only straight-line assignments with unique destinations. No nested
  # assignment, control transfer, capture or block. Require a literal or
  # local tail, not a heap read. Calls may raise. On normal return assume
  # no external changes to local bindings or mutation of the result type.
  def self.slice(node)
    return unless Parser::AST::Node === node && node.type == :begin
    *prefix, tail = node.children
    return unless tail && SIMPLE.include?(tail.type)
    needed = Set.new
    reads(tail, needed)
    seen = Set.new
    dropped = []
    kept = [tail]
    prefix.reverse_each do |statement|
      return unless statement.type == :lvasgn
      name, rhs = statement.children
      return unless seen.add?(name)
      deps = Set.new
      return unless rhs && reads(rhs, deps)
      if needed.delete?(name)
        kept << statement
        needed.merge(deps)
      else
        dropped << [name, statement.loc.expression.begin_pos]
      end
    end
    return if dropped.empty?
    [kept.reverse, dropped]
  end

  def overload_by_untyped?(node, typing, block: false)
    return super unless ENV["SLICE_PROBE"] == "1" && ENV["SIGFACTORY_LAST_STATEMENT"] == "1" && !block
    plan = DeadChoice.slice(node)
    return super unless plan
    live, removed = plan
    held = live.any? { super(_1, typing) }
    (Thread.current[:dead_choice] ||= []) << [node.loc.expression.begin_pos, removed, held]
    held
  end
end
