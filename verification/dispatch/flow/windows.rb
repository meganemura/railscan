# Local conditional reachability from a guard read up to receiver evaluation.
# No intervening send, assignment, block boundary or nonlocal transfer.
# Assumes an ordinary compiled body and no external mutation of its binding.
require "prism"
require "json"
require "digest"

module GuardWindow
  ALL = %w[nil false truthy].freeze
  module_function

  def read?(node)
    Prism::LocalVariableReadNode === node && node.depth.zero?
  end

  def arms(node)
    case node
    when Prism::IfNode, Prism::UnlessNode
      other = Prism::IfNode === node ? node.subsequent : node.else_clause
      alt = Prism::ElseNode === other ? other.statements : other
      main = node.statements
      main, alt = alt, main if Prism::UnlessNode === node
      [node.predicate, main, alt]
    when Prism::AndNode then [node.left, node.right, nil]
    when Prism::OrNode then [node.left, nil, node.right]
    end
  end

  def follow(node, name, values, path, &emit)
    return unless node
    case node
    when Prism::StatementsNode
      follow(node.body.first, name, values, path, &emit)
    when Prism::ParenthesesNode
      follow(node.body, name, values, path, &emit)
    when Prism::CallNode
      return unless read?(node.receiver) && node.receiver.name == name
      allowed = node.safe_navigation? ? values - ["nil"] : values
      emit.call({offset: node.location.start_offset, finish: node.location.end_offset,
                 selector: node.name, local: name, safe: node.safe_navigation?, path:, allowed:})
    else
      test, yes, no = arms(node)
      return unless read?(test) && test.name == name
      follow(yes, name, values & ["truthy"], path + [[test.location.start_offset, true]], &emit)
      follow(no, name, values - ["truthy"], path + [[test.location.start_offset, false]], &emit)
    end
  end

  def scan(source)
    result = Prism.parse(source)
    return unless result.success?
    rows = {}
    queue = [result.value]
    queue.each do |node|
      queue.concat(node.compact_child_nodes)
      test, = arms(node)
      next unless read?(test)
      follow(node, test.name, ALL, []) do |row|
        # Breadth-first order retains the outermost uninterrupted guard.
        rows[[row[:offset], row[:finish]]] ||= row
      end
    end
    [queue.count { Prism::CallNode === _1 && read?(_1.receiver) }, rows.values]
  end
end

if $PROGRAM_NAME == __FILE__
  counts = Hash.new(0)
  ARGV.sort.each do |path|
    source = File.binread(path).force_encoding("UTF-8")
    counts[:files] += 1
    total, rows = GuardWindow.scan(source)
    unless total
      counts[:parse_errors] += 1
      next
    end
    counts[:local_sends] += total
    next if rows.empty?
    sha = Digest::SHA256.hexdigest(source)
    rows.each do |row|
      counts[row[:allowed].join("|")] += 1
      puts JSON.generate(row.merge(file: path, sha256: sha, certified: false))
    end
  end
  warn counts.inspect
end
