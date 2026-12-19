require_relative "inventory"

# A source exposure screen, not a control-flow or reachability proof.
# Distinguish a captured slot from a block parameter with the same spelling.
module ReassignedScan
  def self.events(node, depth = 0, looped = false, &emit)
    return if !node || node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) ||
              node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
    depth += 1 if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
    looped ||= node.is_a?(Prism::WhileNode) || node.is_a?(Prism::UntilNode) || node.is_a?(Prism::ForNode)
    if (node.is_a?(Prism::LocalVariableWriteNode) || node.is_a?(Prism::LocalVariableReadNode)) &&
       node.depth == depth
      emit.call(node,depth,looped)
    end
    node.compact_child_nodes.each { |child| events(child,depth,looped,&emit) }
  end

  def self.keys(body)
    first,changed,observed = {},{},{}
    events(body) do |n,depth,looped|
      key = n.name
      if n.is_a?(Prism::LocalVariableReadNode)
        observed[key] = true if depth.zero? && !looped && changed[key]
      elsif n.value.is_a?(Prism::NilNode) && depth.zero? && !looped
        first[key] = true
      elsif first[key] && (depth.positive? || looped) && !n.value.is_a?(Prism::NilNode)
        changed[key] = true
      end
    end
    observed.keys
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    total = hits = 0
    Dir.glob(File.join(root,"**","*.rb")).sort.each do |f|
      tree = Prism.parse_file(f)
      abort f unless tree.success?
      Inventory.walk(tree.value) do |d,*|
        total += 1
        hits += 1 unless ReassignedScan.keys(d.body).empty?
      end
    end
    raise if total.zero?
    puts "#{root}: #{hits}/#{total}"
  end
end
