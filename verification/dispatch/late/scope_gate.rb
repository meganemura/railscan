require "prism"

# A necessary gate for the single-yield rule only. Ordinary dispatch and
# the installed method's correspondence to this site remain separate.
module ScopeGate
  module_function
  def clean?(src,method_source,fresh:false)
    return false unless fresh
    p = Prism.parse(src)
    return false unless p.success?
    parents = {}.compare_by_identity
    work = [p.value]
    work.each do |n|
      n.compact_child_nodes.each { |child| parents[child] = n; work << child }
    end
    return false if work.any? { Prism::PreExecutionNode === _1 }
    matches = work.grep(Prism::DefNode).select { |d| d.slice == method_source }
    return false unless matches.one? && !matches.first.receiver
    cursor = matches.first
    loop do
      list = parents[cursor]
      return false unless Prism::StatementsNode === list
      list.body.each do |item|
        break if item.equal?(cursor)
        next if Prism::IfNode === item && !item.subsequent &&
          (Prism::FalseNode === item.predicate || Prism::NilNode === item.predicate)
        next if Prism::UnlessNode === item && !item.else_clause && Prism::TrueNode === item.predicate
        # A separate lexical scope cannot activate refinements in its
        # enclosing code. Its other effects are NOT discharged here.
        # Superclass expressions and computed constant paths run
        # before entering the sibling's lexical scope.
        return false unless (Prism::ClassNode === item && !item.superclass &&
          Prism::ConstantReadNode === item.constant_path) ||
          (Prism::ModuleNode === item && Prism::ConstantReadNode === item.constant_path) ||
          (Prism::DefNode === item && !item.receiver)
      end
      cursor = parents[list]
      return true if Prism::ProgramNode === cursor
      return false unless (Prism::ClassNode === cursor && !cursor.superclass ||
        Prism::ModuleNode === cursor) && Prism::ConstantReadNode === cursor.constant_path
    end
  end
end
