# frozen_string_literal: true
require_relative "format_exits"

# A conditional summary. Every syntactic return and fallthrough must send
# the same implicit-receiver method. Never discard a path by argument type.
module UniformExit
  module_function

  def leaves(node)
    case node
    when Prism::StatementsNode then leaves(node.body.last)
    when Prism::IfNode
      leaves(node.statements) + leaves(node.subsequent)
    when Prism::UnlessNode
      leaves(node.statements) + leaves(node.else_clause)
    when Prism::ElseNode then leaves(node.statements)
    when Prism::ReturnNode then []
    else [node]
    end
  end

  def shape(call)
    return unless Prism::CallNode === call && !call.receiver && !call.block
    args = call.arguments&.arguments.to_a.dup
    kw = []
    if Prism::KeywordHashNode === args.last
      args.pop.elements.each do |pair|
        return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
        kw << pair.key.unescaped
      end
      return unless kw.uniq.size == kw.size
    end
    return if args.any? { |a| %i[splat_node forwarding_arguments_node].include?(a.type) }
    {line:call.location.start_line,column:call.location.start_character_column,
     positionals:args.length,keywords:kw}
  end

  def paths(fn)
    return if fn.receiver
    handlers = []
    case fn.body
    when Prism::StatementsNode
      calls = leaves(fn.body)
    when Prism::BeginNode
      return if fn.body.ensure_clause
      # A normal else replaces the protected expression, not explicit returns.
      calls = leaves(fn.body.else_clause || fn.body.statements)
      handler = fn.body.rescue_clause
      while handler
        handlers << handler
        calls.concat(leaves(handler.statements))
        handler = handler.subsequent
      end
    else
      return
    end
    queue = [fn.body]
    queue.each do |n|
      return if %i[def_node class_node module_node singleton_class_node lambda_node ensure_node
        yield_node retry_node redo_node break_node next_node].include?(n.type)
      return if Prism::RescueNode === n && !handlers.include?(n)
      if Prism::ReturnNode === n
        return if n.arguments && n.arguments.arguments.size != 1
        calls.concat(leaves(n.arguments&.arguments&.first))
      end
      queue.concat(n.compact_child_nodes)
    end
    calls
  end

  def scan(fn)
    calls = paths(fn) or return
    shapes = calls.map { shape(_1) }
    return if shapes.empty? || shapes.include?(nil) || !calls.map(&:name).uniq.one?
    {method:fn.name, source:Digest::SHA256.hexdigest(fn.slice), send:calls.first.name, sites:shapes}
  end
end

if $PROGRAM_NAME == __FILE__
  Dir["#{ARGV.fetch(0)}/app/controllers/**/*.rb"].sort.each do |src|
    tree = Prism.parse_file(src)
    raise src unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::DefNode).each do |fn|
      row = UniformExit.scan(fn)
      puts JSON.generate(row.merge(file:src,line:fn.location.start_line)) if row
    end
  end
end
