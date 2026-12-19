# frozen_string_literal: true
require "prism"
require "json"

# Research only. A type certificate for a tail call must come from an
# independent dispatch proof, never from the selected overload alone.
module ExitSlice
  module_function

  def literal(n)
    case n&.type
    when :string_node then "::String"
    when :false_node then "false"
    when :true_node then "true"
    when :nil_node, nil then "nil"
    end
  end

  def exits(body)
    return unless body
    sites = []
    pending = [body]
    until pending.empty?
      n = pending.pop
      next unless Prism::Node === n
      return if %i[block ensure rescue def defs class module sclass yield super zsuper retry redo break next].include?(n.type.to_s.delete_suffix("_node").to_sym)
      if n.type == :return_node
        return if n.arguments && n.arguments.arguments.size > 1 || !literal(n.arguments&.arguments&.first)
        sites << [n.location.start_line,literal(n.arguments&.arguments&.first)]
      end
      pending.concat(n.compact_child_nodes)
    end
    tail = body.type == :statements_node ? body.body.last : body
    return if tail.type == :return_node
    [sites,tail]
  end

  def independent(body)
    sites,tail = exits(body)
    return unless tail && (result = literal(tail))
    (sites.map(&:last) + [result]).uniq
  end

  def profile(body)
    sites,tail = exits(body)
    return {status:"unsupported"} unless tail
    {returns:sites.sort,tail:[tail.location.start_line,tail.type,tail.type == :call_node ? tail.name : nil],
     independent:independent(body)}
  end
end

if $PROGRAM_NAME == __FILE__
  Dir["#{ARGV.fetch(0)}/app/{controllers,models}/**/*.rb"].sort.each do |file|
    parsed = Prism.parse_file(file)
    raise file unless parsed.success?
    root = parsed.value
    queue = [root]
    queue.each do |n|
      next unless Prism::Node === n
      queue.concat(n.compact_child_nodes)
      next unless n.type == :def_node && !n.receiver
      puts JSON.generate([file,n.location.start_line,n.name,ExitSlice.profile(n.body)])
    end
  end
end
