require_relative "inventory"

# Recover candidate paths, never promote lexical matches to dispatch facts.
module SitePaths
  module_function
  def walk(root)
    nodes = [root]
    parents = {}.compare_by_identity
    nodes.each do |node|
      node.compact_child_nodes.each do |child|
        parents[child] = node
        nodes << child
      end
    end
    [nodes,parents]
  end

  def evidence(source)
    parsed = Prism.parse(source)
    return [{hold: :parse}] unless parsed.success?
    nodes, parents = walk(parsed.value)
    nodes.filter_map do |node|
      cb = Callback.extract(node)
      next unless cb
      path = []
      up = parents[node]
      until up.nil? || Prism::DefNode === up
        path << up
        up = parents[up]
      end
      owner = up
      boundary = path.find { |p| Prism::CallNode === p || Prism::MultiWriteNode === p }
      route = case boundary
      when Prism::MultiWriteNode
        index = boundary.value.elements.index(node) if Prism::ArrayNode === boundary.value
        if index && !boundary.rest && boundary.rights.empty? && boundary.lefts.size == boundary.value.elements.size
          target = boundary.lefts[index]
          [:field,target.name] if Prism::InstanceVariableTargetNode === target
        end
      when Prism::CallNode
        kind = if boundary.attribute_write?
          :setter
        elsif Prism::BlockArgumentNode === boundary.block && boundary.block.expression.equal?(node)
          :block
        elsif boundary.arguments&.arguments&.any? { _1.equal?(node) }
          :argument
        else
          :nested
        end
        [kind,boundary.name]
      end
      # Record all potential assignments, including later rebindings. This
      # is not a dominance check and cannot close a captured cell.
      writes = []
      if owner && cb[1] != :self
        walk(owner).first.each do |part|
          next unless Prism::LocalVariableWriteNode === part && part.name == cb[1]
          writes << [part.location.start_offset,part.value.type]
        end
      end
      {cb:,owner:owner&.name,route:,writes:,boundary:boundary&.location&.start_offset,
       hold: :entry_dispatch_and_lifetime}
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGF.each_line do |row|
    item = JSON.parse(row)
    next unless item["sites"]&.any?
    src = File.binread(item.fetch("path"))
    raise "stale" unless Digest::SHA256.hexdigest(src) == item.fetch("sha")
    routes = SitePaths.evidence(src)
    raise "coverage" unless routes.size == item["sites"].size
    puts JSON.generate(item.merge("routes"=>routes))
  end
end
