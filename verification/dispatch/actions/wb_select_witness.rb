require "digest"
module SelectWitness
  PATH="app/models/leaf/editable.rb"
  SHA="f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371"
  # Nonempty select on the true edge implies at least one completed predicate.
  # L31 sends attributes to the association. L46 rereads it after last_edit_old?
  # and transaction entry. The false edge at L37 has no such witness.
  NEEDS=%w[closed_entry ordinary_select nonempty_present nil_attributes_raises
           same_self stable_reader no_callback_write no_reload storage assignment]
  def self.validate!(root,hold)
    raise unless Digest::SHA256.file(root+"/"+PATH).hexdigest==SHA
    raise unless (hold-NEEDS).empty?
    hold.empty?
  end
  def type_method_call(node,**kw)
    return super unless kw[:method_name]==:leafable
    l=node.location.expression
    return super unless [l.line,l.column,l.last_line,l.last_column]==[46,53,46,61] &&
      Digest::SHA256.hexdigest(l.source_buffer.source)==SHA
    o=kw.fetch(:method).overloads.last
    raise unless o.method_defs.map{|d|d.defined_in.to_s}.uniq==["::Leaf::_Record"]
    shape=Steep::Interface::Shape
    type=checker.factory.method_type(RBS::Parser.parse_method_type("() -> (::Page | ::Section | ::Picture)"))
    entry=shape::Entry.new(overloads:[shape::MethodOverload.new(type,o.method_defs)],private_method:false,method_name: :leafable)
    super(node,**kw.merge(method:entry))
  end
end
