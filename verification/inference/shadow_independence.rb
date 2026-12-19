# frozen_string_literal: true
require "prism"
require "digest"
require "json"

# The result of invoking this definition, never a statement about
# whether this definition wins dispatch. Keep H10 on every use.
module ShadowIndependence
  module_function
  def exits(node)
    case node
    when Prism::ReturnNode
      args = node.arguments&.arguments.to_a
      return [["nil",node.location.start_offset]] if args.empty?
      exits(args.first) if args.one?
    when Prism::IfNode,Prism::UnlessNode
      yes = node.statements&.body&.last
      other = Prism::IfNode === node ? node.subsequent : node.else_clause
      no = Prism::ElseNode === other ? other.statements&.body&.last : other
      lhs = exits(yes) or return
      rhs = no ? exits(no) : [["nil",node.location.start_offset]]
      lhs+rhs if rhs
    when Prism::InstanceVariableWriteNode,Prism::LocalVariableWriteNode
      exits(node.value)
    else
      type = {string_node:"::String",interpolated_string_node:"::String",symbol_node:"::Symbol",
        integer_node:"::Integer",float_node:"::Float",self_node:"self",true_node:"true",
        false_node:"false",nil_node:"nil"}[node&.type]
      [[type,node.location.start_offset]] if type
    end
  end

  def derive(fn)
    return if fn.name == :initialize || !(Prism::StatementsNode === fn.body)
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.drop(1).any? { |n| %i[def_node class_node module_node singleton_class_node
      lambda_node begin_node ensure_node retry_node rescue_modifier_node].include?(n.type) }
    return if nodes.grep(Prism::BlockNode).any? { |b| b.breadth_first_search { |n| Prism::ReturnNode === n } }
    paths = [*nodes.grep(Prism::ReturnNode),fn.body.body.last].uniq.flat_map { |n| exits(n) or return }
    {paths:paths.uniq,types:paths.map(&:first).uniq,verified:false,requires:"invocation of this exact definition"}
  end

  def scan(path)
    src = File.read(path)
    parsed = Prism.parse(src)
    raise path unless parsed.success?
    digest = Digest::SHA256.hexdigest(src)
    nodes = [parsed.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::DefNode).map do |fn|
      calls = []
      fn.breadth_first_search { |n| calls << n.name if Prism::CallNode === n; false }
      {path:,digest:,line:fn.location.start_line,name:fn.name,calls:,proof:derive(fn)}
    end
  end
end
if $PROGRAM_NAME == __FILE__
  ARGV.each do |dir|
    defs = Dir[dir+"/lib/**/*.rb"].flat_map { ShadowIndependence.scan(_1) }
    affected = defs.select { _1[:calls].any? }
    candidates = affected.select { _1[:proof] }
    warn [File.basename(dir),defs.size,affected.size,candidates.size].inspect
    candidates.each { puts JSON.generate(_1) }
  end
end
