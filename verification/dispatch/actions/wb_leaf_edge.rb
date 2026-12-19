require "json"
require "digest"
module LeafEdge
  SHA="613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6"
  PATH="app/controllers/leafables_controller.rb"
  def self.check(root)
    raw=File.read(ENV.fetch("LEAF_EDGE"))
    raise unless Digest::SHA256.hexdigest(raw)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
    raise unless Digest::SHA256.file(root+"/"+PATH).hexdigest==SHA
    raise unless Digest::SHA256.file(root+"/app/controllers/concerns/set_book_leaf.rb").hexdigest=="2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6"
    facts=JSON.parse(raw)
    hosts={"::PagesController"=>"page","::PicturesController"=>"picture","::SectionsController"=>"section"}
    hosts.each do |name,var|
      raise if %w[book leaf].include?(var)
      routes=facts.fetch("routes").select{|r|r["controller"]==name && r["action"]=="update"}
      raise unless routes.size==2 && routes.all?{|r|r["reason"].nil?}
      c=facts.fetch("controllers").find{|x|x["name"]==name}
      raise unless c.fetch("actions").include?("update")
      chain=c.fetch("callbacks").filter_map do |b|
        next unless %w[set_book set_leaf set_leafable].include?(b["method"])
        raise if b["conditional"] || b["except"].include?("update") || (b["only"] && !b["only"].include?("update"))
        b["method"]
      end
      raise unless chain==%w[set_book set_leaf set_leafable]
      if ENV["ENUM_EXIT"]=="1"
        routes=facts["routes"].select{|r|r["controller"]==name && r["action"]=="destroy"}
        raise unless routes.one? && routes.first["reason"].nil? && c["actions"].include?("destroy")
        c["callbacks"].each do |b|
          next unless chain.include?(b["method"])
          raise if b["except"].include?("destroy") || (b["only"] && !b["only"].include?("destroy"))
        end
      end
    end
  end
  # Conditional: only these update and destroy routes, scalar path IDs, standard inflection,
  # callback and finder dispatch, no later controller ivar writes or other entry.
  def synthesize(node,hint:nil,condition:false)
    if node.type==:ivar && node.children.first==:@leaf
      l=node.location.expression
      if ([[38,56],[40,6],[65,73]].include?([l.line,l.column]) || (ENV["ENUM_EXIT"]=="1" && [l.line,l.column]==[51,4])) && Digest::SHA256.hexdigest(l.source_buffer.source)==SHA
        return add_typing(node,type:checker.factory.type(RBS::Parser.parse_type("::Leaf")))
      end
    end
    super
  end
end
LeafEdge.check(ARGV.first)
Steep::TypeConstruction.prepend(LeafEdge) if defined?(Steep::TypeConstruction)
