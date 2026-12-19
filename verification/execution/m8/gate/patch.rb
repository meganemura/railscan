path="trial/lib/sigfactory/project.rb"
s=File.read("main/lib/sigfactory/project.rb")
s.sub!("      return calls unless nodes.any? { %i[while until while_post until_post for].include?(_1.type) }","      return calls unless nodes.any? { %i[while until while_post until_post for break].include?(_1.type) }")
s.sub!("          pending << parts.first << parts.last\n        when :or", "          return true if carried_break?(part)\n          pending << parts.first << parts.last\n        when :or") or raise
s.sub!("      when :block, :numblock, :itblock\n        return true if check.call(node)\n        # A fold", "      when :block, :numblock, :itblock\n        return true if carried_break?(node) || check.call(node)\n        # A fold") or raise
s.sub!("    def loop_source?(value, parents)", <<~'CODE'.lines.map{|l|"    "+l}.join+"    def loop_source?(value, parents)")
def carried_break?(block)
  pending = [block.children.last]
  until pending.empty?
    n = pending.pop
    next unless n.is_a?(::Parser::AST::Node)
    case n.type
    when :break then return true
    when :block, :numblock, :itblock then pending << n.children.first
    when :while, :until, :while_post, :until_post, :def, :defs, :class, :module, :sclass then next
    when :for then pending << n.children[1]
    else pending.concat(n.children)
    end
  end
  false
end
CODE
File.write(path,s)
