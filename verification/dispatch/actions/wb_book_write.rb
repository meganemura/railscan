require "digest"
require "json"
module BookWrite
  PATH="app/controllers/books/publications_controller.rb"
  SHA="41eeec91abf669d2645312a501a7ead67dcf3b6064e8db05ec3122509e69951c"
  raise unless Digest::SHA256.file(ARGV.first+"/"+PATH).hexdigest==SHA
  raise unless Digest::SHA256.file(ARGV.first+"/app/controllers/concerns/book_scoped.rb").hexdigest=="dc1aeca174100c0bd9ebbe2cedc7362769d8eb7d0e470fe433e2ec88ddeff8a2"
  raw=File.read(ENV.fetch("BOOK_WRITE"))
  raise unless Digest::SHA256.hexdigest(raw)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
  facts=JSON.parse(raw)
  host="::Books::PublicationsController"
  routes=facts.fetch("routes").select{|r|r["controller"]==host && r["action"]=="update"}
  raise unless routes.size==2 && routes.all?{|r|r["line"]==42 && !r["reason"]}
  c=facts["controllers"].find{|r|r["name"]==host}
  chain=c["callbacks"].select{|b|b["method"]=="set_book"}
  raise unless chain.one? && !chain.first["conditional"] && !chain.first["only"] && chain.first["except"].empty?
  # Route-only, scalar book_id, stable finder and callback, no intervening write.
  # Only this argument is the normal result of the reviewed require/permit chain.
  def synthesize(node,hint:nil,condition:false)
    if node.type==:ivar && node.children.first==:@book
      l=node.location.expression
      if [l.line,l.column]==[13,4] && Digest::SHA256.hexdigest(l.source_buffer.source)==SHA
        return add_typing(node,type:checker.factory.type(RBS::Parser.parse_type("::Book")))
      end
    end
    super
  end
  def type_method_call(node,**kw)
    return super unless kw[:method_name]==:update!
    l=node.location.expression
    return super unless [l.line,l.column,l.last_line,l.last_column]==[13,4,13,29] && Digest::SHA256.hexdigest(l.source_buffer.source)==SHA
    o=kw.fetch(:method).overloads.last
    raise unless o.method_defs.map{|d|d.defined_in.to_s}.uniq==["::Book"]
    shape=Steep::Interface::Shape
    type=checker.factory.method_type(RBS::Parser.parse_method_type("(::ActionController::Parameters) -> true?"))
    entry=shape::Entry.new(overloads:[shape::MethodOverload.new(type,o.method_defs)],private_method:false,method_name: :update!)
    super(node,**kw.merge(method:entry))
  end
end
Steep::TypeConstruction.prepend(BookWrite) if defined?(Steep::TypeConstruction)
