# frozen_string_literal: true
# Definition index from ④ pd1526 54793228. Only for the synthetic replay.
module FoldTargets
  def self.index(root,ledger,facts)
    targets=ledger["methods"].select { _1["cause"]=="definition missing" }.to_h { [_1.fetch("key"),[]] }
    facts.dig("inputs","files").each do |path,sha|
      next unless path.end_with?(".rb") && File.file?("#{root}/#{path}")
      raise path unless Digest::SHA256.file("#{root}/#{path}").hexdigest==sha
      tree=Prism.parse_file("#{root}/#{path}")
      raise path unless tree.success?
      walk=lambda do |node,owner,single|
        case node
        when Prism::ClassNode,Prism::ModuleNode
          next unless Prism::ConstantReadNode===node.constant_path
          walk.call(node.body,"#{owner}::#{node.constant_path.slice}",false)
        when Prism::SingletonClassNode
          walk.call(node.body,owner,true) if Prism::SelfNode===node.expression
        when Prism::ProgramNode,Prism::StatementsNode
          node.compact_child_nodes.each { walk.call(_1,owner,single) }
        when Prism::DefNode
          next if node.receiver && !(Prism::SelfNode===node.receiver)
          targets[[owner,single||!!node.receiver,node.name.to_s]]&.push({kind:"definition",path:,sha:,byte:node.name_loc.start_offset})
        when Prism::CallNode
          next unless !node.receiver && !node.block && [:attr_accessor,:attr_writer,:attr_reader].include?(node.name)
          (node.arguments&.arguments || []).grep(Prism::SymbolNode).each do |arg|
            names=[]
            names << [arg.unescaped,"reader"] unless node.name==:attr_writer
            names << [arg.unescaped+"=","writer"] unless node.name==:attr_reader
            names.each do |name,kind|
              targets[[owner,single,name]]&.push({kind:,path:,sha:,byte:arg.location.start_offset,macro:node.name})
            end
          end
        end
      end
      walk.call(tree.value,"",false)
    end
    targets
  end
end
