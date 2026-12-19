module TableLiteral
  def self.pairs(node,klass)
    throw :skip unless Prism::HashNode===node && !node.elements.empty?
    result=node.elements.map do |e|
      throw :skip unless Prism::AssocNode===e && klass===e.key
      [e.key.unescaped,yield(e.value)]
    end
    throw :skip unless result.map(&:first).uniq.size==result.size
    result
  end

  def self.lower(x)
    catch(:skip) do
      if Prism::HashNode===x
        rows=pairs(x,Prism::SymbolNode) do |child|
          pairs(child,Prism::SymbolNode) do |s|
            throw :skip unless Prism::StringNode===s
            s.unescaped
          end
        end
        return {kind: :table,shape:{table:{rows:rows}},retained:true}
      end
      return unless Prism::CallNode===x && !x.safe_navigation? && x.name==:freeze &&
        !x.arguments && !x.block && Prism::ArrayNode===x.receiver && !x.receiver.elements.empty?
      rows=x.receiver.elements.map do |row|
        pairs(row,Prism::StringNode) do |v|
          if Prism::StringNode===v
            {scalar:{value:v.unescaped}}
          elsif Prism::ArrayNode===v && v.elements.all?{|e|Prism::StringNode===e}
            {words:{items:v.elements.map(&:unescaped)}}
          else
            throw :skip
          end
        end
      end
      {kind: :records,shape:{records:{rows:rows}},retained:true}
    end
  end
end
