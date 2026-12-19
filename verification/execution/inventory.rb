require "prism"
require "json"
require "digest"
require "fileutils"

module Inventory
  AREAS = %w[models controllers jobs helpers].freeze

  def self.walk(node, scope = [], singleton = false, &block)
    case node
    when Prism::ConstantWriteNode
      call = node.value
      if call.is_a?(Prism::CallNode) && call.name == :define && call.receiver&.slice == "Data" &&
          call.block.is_a?(Prism::BlockNode)
        call.compact_child_nodes.each do |part|
          if part.is_a?(Prism::BlockNode)
            walk(part, scope + [node.name.to_s], false, &block)
          else
            walk(part, scope, singleton, &block)
          end
        end
        return
      end
    when Prism::ClassNode, Prism::ModuleNode
      path = node.constant_path.slice
      scope = (path.start_with?("::") ? [] : scope) + path.delete_prefix("::").split("::")
      singleton = false
    when Prism::SingletonClassNode
      singleton = true
      scope = ["?"] unless node.expression.is_a?(Prism::SelfNode)
    when Prism::DefNode
      owner = node.receiver && !node.receiver.is_a?(Prism::SelfNode) ? "?" : scope.join("::")
      yield node, owner, singleton || !!node.receiver
    end
    node.compact_child_nodes.each { |child| walk(child, scope, singleton, &block) }
  end

  def self.nodes(node, &block)
    return unless node
    yield node
    return if node.is_a?(Prism::DefNode)
    node.compact_child_nodes.each { |child| nodes(child, &block) }
  end

  def self.baseline?(n)
    case n
    when Prism::StatementsNode then n.body.size == 1
    when Prism::ParenthesesNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode then true
    when Prism::LocalVariableReadNode then n.name == :x
    when Prism::InstanceVariableWriteNode then n.name == :@record
    when Prism::AndNode, Prism::OrNode then %w[&& ||].include?(n.operator_loc.slice)
    when Prism::IfNode then n.if_keyword_loc.nil?
    when Prism::ElseNode then n.else_keyword_loc.slice == ":"
    when Prism::CallNode
      %w[record raise()].include?(n.slice) || (n.safe_navigation? && n.name == :nil? && !n.arguments && !n.block)
    else false
    end
  end

  KINDS = {required_parameter_node: "req",optional_parameter_node: "opt",
           rest_parameter_node: "rest",required_keyword_parameter_node: "keyreq",
           optional_keyword_parameter_node: "key",keyword_rest_parameter_node: "keyrest",
           block_parameter_node: "block"}.freeze

  def self.parameters(d)
    return [] unless d.parameters
    d.parameters.compact_child_nodes.map do |n|
      [KINDS.fetch(n.type,"unsupported"),n.respond_to?(:name) ? n.name&.to_s : nil]
    end
  end

  def self.measure(root, output, compiler = nil)
    FileUtils.mkdir_p(output)
    rows = []
    files = {}
    AREAS.each do |area|
      dir = File.join(root, "app", area)
      raise "missing #{dir}" unless File.directory?(dir)
      Dir.glob("app/#{area}/**/*.rb", base: root).sort.each do |path|
        src = File.binread(File.join(root, path))
        digest = files[path] = Digest::SHA256.hexdigest(src)
        parsed = Prism.parse(src)
        raise "parse failure #{path}" unless parsed.success?
        walk(parsed.value) do |d, owner, singleton|
          missing = []
          nodes(d.body) { |n| missing << n.type unless baseline?(n) }
          row = {area: area, file: path, sha: digest, owner: owner, singleton: singleton,
                 name: d.name.to_s, params: parameters(d), line: d.location.start_line, start: d.location.start_offset,
                 stop: d.location.end_offset, old_missing: missing.tally}
          compiler&.call(d, row)
          rows << row
        end
      end
    end
    stats = (AREAS + ["all"]).to_h do |area|
      group = rows.select { |r| area == "all" || r[:area] == area }
      counts = %i[old_missing missing].to_h do |key|
        h = Hash.new(0)
        group.each { |r| r.fetch(key, {}).each { |k,n| h[k] += n } }
        [key,h.sort_by { |k,n| [-n,k.to_s] }.to_h]
      end
      n = group.count { |r| r[:ir] }
      [area, {defs: group.size, lowered: compiler && n,
              pct: compiler && !group.empty? ? (100.0*n/group.size).round(3) : nil, **counts}]
    end
    {files: files, rows: rows, stats: stats}.each do |key,val|
      File.write(File.join(output, "#{key}.json"), JSON.generate(val))
    end
    puts JSON.generate(stats)
  end
end

Inventory.measure(*ARGV) if $PROGRAM_NAME == __FILE__
