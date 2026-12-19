path="lib/sigfactory/scarp_project.rb"
s=File.read("main/"+path)
s.sub!("        entries.map do |entry|\n          place =",<<~'CODE'.lines.map{|l|"        "+l}.join+"        entries.map do |entry|\n          place =") or raise
unless containers.empty?
  tree = Prism.parse_file(File.join(@root, path))
  tree.value.breadth_first_search do |node|
    if node.is_a?(Prism::LocalVariableWriteNode) && node.value.is_a?(Prism::HashNode)
      uncertain = node.value.elements.any? do |e|
        next false unless e.is_a?(Prism::AssocNode)
        value = e.value
        value = value.body.body.first while value.is_a?(Prism::ParenthesesNode) && value.body.is_a?(Prism::StatementsNode) && value.body.body.one?
        next false unless value.is_a?(Prism::IfNode)
        branches = [value.statements, value.subsequent&.statements]
        branches.compact.any? { |arm| !self.class.literal?(arm.body.last) }
      end
      if uncertain
        handed << [node.location.start_line, node.location.start_column]
      end
    end
    false
  end
end
CODE
File.write("hashfix/"+path,s)
