# frozen_string_literal: true
module DefaultStorage
  module_function
  def solve(root,rows,spaces,storage,state)
    fields = {}
    proofs = []
    writes = nil
    state.each do |(owner,kind,param),value|
      next unless kind == :default_keyword
      init = rows.select { _1[:key] == [owner,:instance,:initialize] }
      next unless init.one?
      init = init.first
      ns = spaces.fetch(owner.delete_prefix("::"))
      next unless ns.one?
      parameters = init[:node].parameters
      next if parameters.breadth_first_search { |n| n.respond_to?(:name) && n.name == param && !(Prism::OptionalKeywordParameterNode === n || Prism::LocalVariableReadNode === n) }
      b = init[:node].body
      next unless Prism::StatementsNode === b
      prefix = b.body.take_while { Prism::InstanceVariableWriteNode === _1 && Prism::LocalVariableReadNode === _1.value }
      prefix.select { _1.value.name == param }.each do |write|
        name = write.name
        next unless storage[[owner,:instance,name]].empty?
        setter = "#{name.to_s.delete_prefix('@')}="
        next if ns.first.fetch("defined_methods").any? { _1["name"] == setter }
        writes ||= inventory(root)
        sites = writes[name]
        next unless sites == [[init[:path],write.location.start_offset]]
        next unless writes[:dynamic].empty?
        key = [owner,:ivar,name]
        fields[key] = "(#{value})?"
        proofs << {key:,param:,value:,sites:,source:init.values_at(:key,:sha,:site),initial:"nil",
          requires:"all relevant writers including prepends, ancestors, generated methods and external code visible; standard initialization, no reflective writes"}
      end
    end
    [fields,proofs]
  end

  def inventory(root)
    writes = Hash.new { |h,k| h[k] = [] }
    Dir.glob("#{root}/app/**/*.rb").sort.each do |file|
      parsed = Prism.parse_file(file)
      raise "invalid source" unless parsed.success?
      path = file.delete_prefix("#{root}/")
      tree = [parsed.value]
      tree.each { tree.concat(_1.compact_child_nodes) }
      tree.each do |node|
        site = [path,node.location.start_offset]
        if Prism::CallNode === node
          writes[:dynamic] << site if [:instance_variable_set,:remove_instance_variable,:class_eval,:module_eval,:eval,:local_variable_set,:binding].include?(node.name)
          if [:attr_accessor,:attr_writer].include?(node.name)
            node.arguments&.arguments&.each do |arg|
              if Prism::SymbolNode === arg || Prism::StringNode === arg
                writes[:"@#{arg.unescaped}"] << site
              else
                writes[:dynamic] << site
              end
            end
          end
        elsif node.class.name.start_with?("Prism::InstanceVariable") && !(Prism::InstanceVariableReadNode === node)
          writes[node.name] << site
        end
      end
    end
    writes
  end
end
