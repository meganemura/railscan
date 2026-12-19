# frozen_string_literal: true

module SingletonProjection
  module_function

  def solve(root,rows,positions,state,spaces)
    results = {}
    proof = []
    state.each do |(owner,kind,field),type|
      next unless kind == :ivar && (target = type[/\A\(singleton\((::[\w:]+)\)\)\?\z/,1])
      factory = rows.select { _1[:key] == [target,:singleton,:[]] && _1[:types]&.last == target }
      next unless factory.one?
      names = [target.delete_prefix("::")]
      descendants = []
      names.each do |parent|
        spaces.values.flatten.each do |ns|
          next unless ns["superclass"] == parent && !names.include?(ns["name"])
          descendants << ns
          names << ns["name"]
        end
      end
      next if descendants.any? { |ns| ns["defined_methods"].any? { _1["singleton"] && _1["name"] == "[]" } }
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      init = local.find { _1[:key].last == :initialize }
      next unless init
      reader = field.to_s.delete_prefix("@").to_sym
      next if local.any? { _1[:key].last == reader }
      source = Prism.parse_file(File.join(root,init[:path])).value
      nodes = [source]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      classes = nodes.grep(Prism::ClassNode).select { Prism::StatementsNode === _1.body &&
        _1.body.body.any? { |n| Prism::DefNode === n && n.location.start_offset == init[:node].location.start_offset } }
      next unless classes.one?
      declarations = classes.first.body.body.grep(Prism::CallNode).select do |n|
        n.name == :attr_reader && !n.receiver && n.arguments&.arguments&.any? { Prism::SymbolNode === _1 && _1.unescaped == reader.to_s }
      end
      next unless declarations.one? && ArrayReader.reached?(positions,init[:path],declarations.first,"::Module#attr_reader")
      local.each do |row|
        next unless row[:types]&.last == "untyped"
        b = row[:node].body
        next unless Prism::StatementsNode === b && b.body.one?
        branch = b.body.first
        next unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
        parts = [branch.statements,branch.subsequent.statements]
        next unless parts.all? { _1&.body&.one? }
        arms = parts.map { _1.body.first }
        next unless arms.grep(Prism::NilNode).one?
        op = arms.grep(Prism::CallNode).first
        next unless CountRegion.ordinary?(op) && op.name == :[] && op.arguments&.arguments&.one?
        recv = op.receiver
        next unless CountRegion.ordinary?(recv) && recv.name == reader && !recv.receiver && !recv.arguments
        next unless ArrayReader.reached?(positions,row[:path],recv,"#{owner}##{reader}")
        next if branch.breadth_first_search { |n| [:return_node,:block_node,:lambda_node,:begin_node,:break_node].include?(n.type) }
        key = [owner,:return,row[:key].last]
        results[key] = "#{target}?"
        proof << {key:,field:,type:,family:names,factory:factory.first.values_at(:key,:types,:sha,:path,:site),
          reader:,declaration:declarations.first.location.start_offset,source:row.values_at(:sha,:path,:site),
          requires:"ordinary attr_reader, all subclasses preserve [] signature; nil has no [] normal result; stable dispatch and no hidden storage mutation"}
      end
    end
    [results,proof]
  end
end
