# Fixture-side conformance. This runner creates only its own rows.
require "prism"
require "digest"
Rails.application.eager_load!

def site(m)
  file,line = m.source_location
  file = Pathname.new(file).relative_path_from(Rails.root).to_s
  src = File.read(file)
  result = Prism.parse(src)
  raise unless result.success?
  defs = result.value.breadth_first_search { |n| Prism::DefNode === n && n.location.start_line == line && n.name == m.name }
  raise unless defs
  {file:,line:,span:[defs.location.start_offset,defs.location.end_offset],sha:Digest::SHA256.hexdigest(src)}
end

app = DeliveryStatus
model = Tracking::Shipment
query = app.method(:delivered?)
inner = model.instance_method(:delivered?)
raise unless query.owner == app.singleton_class && inner.owner == model
assoc = model.reflect_on_association(:scans)
raise unless assoc.macro == :has_many && assoc.klass == Tracking::Scan && !assoc.scope
raise unless model.instance_method(:scans).owner == model.generated_association_methods
raise unless model.method(:find_by!).owner == ActiveRecord::Base.method(:find_by!).owner
row = model.create!(number:SecureRandom.hex)
proxy = row.scans
raise unless proxy.method(:exists?).owner == ActiveRecord::FinderMethods
raise unless query.call(row.number) == false
proxy.create!(place:"door")
raise unless query.call(row.number) == true
begin
  query.call(SecureRandom.hex)
  raise "missing shipment returned"
rescue ActiveRecord::RecordNotFound
end
mode = nil
model.after_find do |r|
  case mode
  when :id then r.id = nil
  when :deleted then model.where(id:r.id).delete_all
  when :inner then r.define_singleton_method(:delivered?) { :outside }
  when :proxy then r.scans.define_singleton_method(:exists?) { |*| :outside }
  end
end
values = [:id,:inner,:proxy,:deleted].map do |variant|
  mode = variant
  query.call(row.number)
end
raise values.inspect unless values == [false,:outside,:outside,true]
raise unless app.method(:delivered?) == query && model.instance_method(:delivered?) == inner
File.write("chain.json",JSON.pretty_generate({owner:app.name,name:query.name,model:model.name,association:assoc.name,
  target:assoc.klass.name,caller:site(query),callee:site(inner),variants:values,accepted:false}))
