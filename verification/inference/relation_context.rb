# frozen_string_literal: true
require_relative "finder_shape"

# Conditional on a protocol obligation for the other operand. Never export a
# universal signature for a public method from a zero-argument use.
module RelationContext
  module_function

  def index(root)
    methods = Hash.new { |h,k| h[k] = [] }
    Dir["#{root}/app/models/**/*.rb"].sort.each do |path|
      tree = Prism.parse_file(path)
      raise path unless tree.success?
      tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
        next unless Prism::StatementsNode === mod.body
        mod.body.body.grep(Prism::CallNode).each do |call|
          next unless call.name == :class_methods && !call.receiver && Prism::BlockNode === call.block
          next unless Prism::StatementsNode === call.block.body
          owner = "::" + mod.constant_path.slice.delete_prefix("::") + "::ClassMethods"
          call.block.body.body.grep(Prism::DefNode).each do |fn|
            methods[[owner,fn.name]] << [fn,Digest::SHA256.file(path).hexdigest] unless fn.receiver
          end
        end
      end
    end
    methods
  end

  def plain(n)
    Prism::CallNode === n && !n.receiver && !n.arguments && !n.block
  end

  def infer(definition,scope,expected,index)
    pending = [scope]
    seen = {}
    requirements = []
    until pending.empty?
      name = pending.pop
      next if Array === seen[name]
      return if seen.key?(name)
      defs = definition.methods.fetch(name).defs
      return if defs.empty?
      if defs.all? { _1.type.type.return_type.to_s == expected }
        seen[name] = defs.map { |d| [d.type.to_s,Digest::SHA256.hexdigest(d.member.location.buffer.content)] }
        next
      end
      return unless defs.one? && defs.first.type.type.return_type.to_s == "untyped"
      entries = index.fetch([defs.first.defined_in.to_s,name],[])
      return unless entries.one?
      fn,sha = entries.first
      return unless Prism::StatementsNode === fn.body && fn.body.body.one?
      kw = fn.parameters&.keywords&.first
      return unless Prism::OptionalKeywordParameterNode === kw && fn.parameters.compact_child_nodes.one?
      return unless Prism::CallNode === kw.value && Prism::ConstantReadNode === kw.value.receiver && !kw.value.arguments && !kw.value.block
      seen[name] = {sha:,line:fn.location.start_line,default:kw.value.slice,decl:defs.first.type.to_s}
      node = fn.body.body.first
      if Prism::IfNode === node
        return unless Prism::ElseNode === node.subsequent
        return if node.predicate.breadth_first_search { |n| %i[return_node block_node yield_node].include?(n.type) }
        [node.statements,node.subsequent.statements].each do |branch|
          return unless branch&.body&.one? && plain(branch.body.first)
          pending << branch.body.first.name
        end
      else
        return unless Prism::CallNode === node && node.name == :distinct && !node.arguments && !node.block && !node.safe_navigation?
        join = node.receiver
        return unless Prism::CallNode === join && join.name == :or && !join.block && !join.safe_navigation?
        return unless join.arguments&.arguments&.one? && plain(join.arguments.arguments.first)
        left = join.receiver
        return unless Prism::CallNode === left && !left.arguments && !left.block && !left.safe_navigation?
        return unless Prism::LocalVariableReadNode === left.receiver && left.receiver.name == kw.name
        requirements << {default:kw.value.slice,association:left.name,required_relation:expected,
          assumes:"on normal execution this default association yields the matching relation or collection proxy; standard or and distinct preserve its model"}
        pending << join.arguments.arguments.first.name
      end
    end
    {seen:,requirements:}
  end
end
