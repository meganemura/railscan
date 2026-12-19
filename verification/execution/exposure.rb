require_relative "inventory"

# Direct assignments only. Visit the RHS before registering its write.
# Keep closure depth and repeated/exceptional control separate.
module Exposure
  def self.visit(n, depth = 0, context = [], &emit)
    return unless n
    case n
    when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
      return
    when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode,
         Prism::LocalVariableAndWriteNode, Prism::LocalVariableOrWriteNode
      visit(n.value,depth,context,&emit)
      emit.call(n,context) if n.depth == depth
      return
    when Prism::LocalVariableReadNode
      emit.call(n,context) if n.depth == depth
    when Prism::BlockNode, Prism::LambdaNode
      depth += 1
      context = context + [n.type]
    when Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::RescueNode, Prism::EnsureNode
      context = context + [n.type]
    end
    n.compact_child_nodes.each { |child| visit(child,depth,context,&emit) }
  end

  def self.examine(d, extended: true)
    written = extended ? Inventory.parameters(d).filter_map(&:last).to_h { |k| [k.to_sym,true] } : {}
    risky = {}
    read_after = {}
    visit(d.body) do |n,context|
      key = n.name
      if !(Prism::LocalVariableReadNode === n)
        next unless extended || Prism::LocalVariableWriteNode === n
        risky[key] ||= context if written[key] && !context.empty?
        written[key] = true
      elsif risky.key?(key)
        read_after[key] = true
      end
    end
    exits = []
    Inventory.nodes(d.body) do |n|
      exits.concat(n.arguments.arguments) if Prism::ReturnNode === n && n.arguments
    end
    exits << d.body.body.last if Prism::StatementsNode === d.body
    direct = exits.any? do |n|
      Prism::LocalVariableReadNode === n && n.depth.zero? && read_after[n.name]
    end
    [risky.any?,read_after.any?,direct]
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    counts = [0]*6
    total = 0
    Inventory::AREAS.each do |area|
      Dir.glob(File.join(root,"app",area,"**","*.rb")).sort.each do |path|
        tree = Prism.parse_file(path)
        abort path unless tree.success?
        Inventory.walk(tree.value) do |d,*|
          total += 1
          flags = Exposure.examine(d,extended:false) + Exposure.examine(d)
          counts.each_index { |i| counts[i] += 1 if flags[i] }
          puts [path,d.location.start_line,d.name].join(" ") if flags.last
        end
      end
    end
    raise if total.zero?
    p [root,total,*counts]
  end
end
