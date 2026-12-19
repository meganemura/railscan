require_relative "../../bridge133"
module ReaderInventory
  module_function
  def sources(root)
    rows=Inventory.sources(root)
    ids=[]
    rows.each do |r|
      r[:key]=r[:key].map(&:to_s)
      r[:signature]=(r[:node].parameters&.compact_child_nodes || []).map{|n|[Bridge133::KINDS.fetch(n.type),n.name&.to_s]}
      r[:slots]=(0..r[:signature].length).map do |i|
        id=JSON.generate([*r.values_at(:key,:path,:sha,:site),i])
        ids<<id
        {index:ids.length-1,id:id}
      end
    end
    raise unless rows.size==769 && ids.size==1143 && Digest::SHA256.hexdigest(JSON.generate(ids))==
      "86e4e269e625a2be414aeb7c174010b28d4d09b374df26eafcd2abdeadc49e42"
    rows
  end
end
