module Composite
  def self.analyze(v,owner,facts,path,line)
    return unless Prism::CallNode===v && v.name==:freeze && !v.arguments && !v.block && !v.safe_navigation?
    keys=[]
    vals=[]
    case x=v.receiver
    when Prism::ArrayNode
      vals=x.elements
    when Prism::HashNode
      return unless x.elements.all?{|a|Prism::AssocNode===a}
      keys=x.elements.map(&:key)
      vals=x.elements.map(&:value)
    else return
    end
    return if vals.empty? || !keys.all?{|k|Prism::SymbolNode===k}
    parts=vals.map do |a|
      case a
      when Prism::StringNode then {kind:"::String",source:""}
      when Prism::SymbolNode then {kind:"::Symbol",source:""}
      when Prism::ConstantReadNode
        key=[owner,a.name.to_s]
        hits=facts.fetch(key,[])
        return unless hits.one? && hits.first[:path]==path && hits.first[:line]<line && hits.first[:kind]==:string_node
        {kind:"::String",source:JSON.generate(key)}
      else return
      end
    end
    kinds=parts.map{|p|p[:kind]}.uniq
    return unless kinds.one?
    ty=if keys.empty?
      return unless kinds.first=="::String"
      "::Array[::String]"
    else
      "::Hash[::Symbol, #{kinds.first}]"
    end
    {kind: :composite,inferred:ty,keys:keys.map{{kind:"::Symbol",source:""}},vals:parts,frozen:true}
  end
end
