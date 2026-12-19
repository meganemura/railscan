# frozen_string_literal: true

require "rbs"
require "prism"

# Count every literal app def, including defs without a matching generated
# declaration. A synthetic optional block on every Ruby def is not a formal.
class FlowCounts
  def initialize(root)
    @defs = []
    Dir.glob("app/**/*.rb", base: root).sort.each do |path|
      visit(Prism.parse_file(File.join(root,path)).value,"",path)
    end
  end

  def visit(node, owner, path)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      owner = [owner,node.constant_path.slice].join("::")
    when Prism::DefNode
      params = node.parameters&.compact_child_nodes || []
      @defs << [[owner,!!node.receiver,node.name],path,node.location.start_line,params.size,!!node.parameters&.block]
    end
    node.compact_child_nodes.each { visit(_1,owner,path) }
  end

  def score(signatures)
    index = Hash.new { |h,k| h[k] = [] }
    signatures.each_value do |src|
      RBS::Parser.parse_signature(src).last.each do |decl|
        next unless decl.respond_to?(:members)
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          index[[decl.name.to_s,m.kind == :singleton,m.name]].concat(m.overloads)
        end
      end
    end
    @defs.map do |key,path,line,n,block|
      overloads = index[key]
      typed = ->(t) { !!t && !t.to_s.match?(/\b(?:untyped|void)\b/) }
      params = 0
      returns = false
      if overloads.size == 1
        func = overloads.first.method_type.type
        returns = typed.call(func.return_type)
        if func.respond_to?(:required_positionals)
          slots = [*func.required_positionals,*func.optional_positionals,func.rest_positionals,
                   *func.trailing_positionals,*func.required_keywords.values,*func.optional_keywords.values,func.rest_keywords].compact
          params = slots.count { typed.call(_1.type) } if slots.size == n - (block ? 1 : 0)
        end
      end
      constructor = key[2] == :initialize && !key[1]
      total = n + (constructor ? 0 : 1)
      got = params + (returns && !constructor ? 1 : 0)
      grade = if got.zero? then :unknown elsif got == total then :full else :partial end
      {key:,path:,line:,n:,params:,returns: returns && !constructor,constructor:,grade:,overloads: overloads.size}
    end
  end
end
