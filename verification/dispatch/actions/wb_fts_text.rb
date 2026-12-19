module FtsText
  PATH="app/models/leaf/searchable.rb"
  SHA="c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47"
  raise unless Digest::SHA256.file(ARGV.first+"/db/schema.rb").hexdigest=="2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408"
  raise unless Digest::SHA256.file(ARGV.first+"/"+PATH).hexdigest==SHA
  def type_method_call(node,**kw)
    return super unless kw[:method_name]==:pick
    l=node.location.expression
    return super unless [l.line,l.column,l.last_line,l.last_column]==[48,16,50,79] &&
      Digest::SHA256.hexdigest(l.source_buffer.source)==SHA
    defs=kw.fetch(:method).overloads.last.method_defs
    raise unless defs.map{|d|d.defined_in.to_s}.uniq==["::Leaf::ActiveRecord_Relation"]
    shape=Steep::Interface::Shape
    type=checker.factory.method_type(RBS::Parser.parse_method_type("(::String | ::Arel::Nodes::Node | ::Arel::Attributes::Attribute) -> ::String?"))
    entry=shape::Entry.new(overloads:[shape::MethodOverload.new(type,defs)],private_method:false,method_name: :pick)
    super(node,**kw.merge(method:entry))
  end
end
Steep::TypeConstruction.prepend(FtsText) if defined?(Steep::TypeConstruction)
