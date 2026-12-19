require_relative "ar"
require_relative "src/registry"
require_relative "src/signatures"
require "json"
require "set"

def probe(k)
  x=Item.first!
  rel=Item.where(id:x.id)
  case k
  when "find" then Item.find(x.id)
  when "find_by","find_by!","find_or_create_by","find_or_create_by!","find_or_initialize_by","exists?" then Item.public_send(k,id:x.id)
  when "find_signed" then Item.find_signed("bad")
  when "or" then rel.or(Item.none)
  when "where","rewhere","create_with" then rel.public_send(k,name:"a")
  when "not" then Item.where.not(name:"b")
  when "associated","missing" then Item.where.public_send(k,:parts)
  when "joins","eager_load","includes","preload","left_joins","left_outer_joins" then Item.public_send(k,:parts)
  when "new","build","create","create!" then Item.public_send(k,name:"b")
  when "delete_by","destroy_by" then Item.public_send(k,id:-1)
  when "update","update!","assign_attributes","update_columns" then x.public_send(k,name:"b")
  when "update_column" then x.update_column(:name,"a")
  when "increment","decrement","increment!","decrement!" then x.public_send(k,:parent_id)
  when "toggle","toggle!" then x.public_send(k,:flag)
  when "order","reorder","select","group","pick","pluck","maximum","minimum","sum","average" then rel.public_send(k,:id)
  when "calculate" then rel.calculate(:sum,:id)
  else rel.public_send(k)
  end
end
def observe
  value=nil
  Item.transaction(requires_new:true) do
    value=yield
    raise ActiveRecord::Rollback
  end
  value.class.name
rescue StandardError => e
  "raised:#{e.class}"
end
# Only synthetic rows. A class observation cannot prove an RBS result.
rows={}
s=Sigfactory::Signatures
(Sigfactory::Registry::METHODS+Sigfactory::Registry::RELATION_READS).uniq.each do |entry|
  rows["Registry.#{entry.name}"]=observe {probe(entry.name)}
end
%w[ATTRIBUTE SINGULAR BELONGS_TO COLLECTION].each do |kind|
  s.const_get("#{kind}_METHODS").each do |pat,t|
    rows["#{kind}.#{pat}"]=observe do
      record=Item.first!
      name={"ATTRIBUTE"=>"name","SINGULAR"=>"parent","BELONGS_TO"=>"parent","COLLECTION"=>"parts"}.fetch(kind)
      key=pat % name
      arg={"ATTRIBUTE"=>"z","SINGULAR"=>nil,"COLLECTION"=>[]}[kind]
      args=key.end_with?("=") ? [arg] : []
      args=[{name:"child"}] if key.start_with?("build_","create_")
      record.public_send(key,*args)
    end
  end
end
%w[reload replace delete destroy << push concat].each do |name|
  rows["proxy.#{name}"]=observe do
    a=Item.first!.parts
    child=Item.create!(name:"child")
    args=case name
    when "reload" then []
    when "replace","concat" then [[child]]
    else [child]
    end
    a.public_send(name,*args)
  end
end
c=JSON.parse(File.read("src/contracts.json"))["contracts"]
c.each_with_index do |r,i|
  k=r["typed"].first&.dig("name")
  next unless r["name"].start_with?("activerecord/") && k
  id="Contract.#{i+1}.#{r["name"]}"
  case k
  when "save","save!","errors" then rows[id]=observe {Item.first!.public_send(k)}
  when "transaction" then rows[id]=observe {Item.transaction { 7 }}
  when "find_each","find_in_batches","in_batches" then rows[id]=observe {Item.all.public_send(k)}
  else rows[id]=rows["Registry.#{k}"] if rows.key?("Registry.#{k}")
  end
end
File.write("observations.json",JSON.pretty_generate(rows))
p rows.size,rows.select { |_,v| v.start_with?("raised:") }
require "action_controller"
require "action_dispatch/middleware/flash"
require "action_mailer"
class ReaderProbeController < ActionController::Base; end
ctrl=ReaderProbeController.new
ctrl.set_request! ActionDispatch::TestRequest.create
ctrl.set_response! ActionDispatch::Response.new
x=Item.first!
more={
  48=>ActiveRecord::Schema[7.1],27=>ctrl.params,10=>ctrl.flash,11=>ctrl.session,
  14=>ctrl.view_context.flash,15=>ctrl.view_context.session,
  22=>ctrl.request,23=>ctrl.response,32=>x.errors,31=>x.errors.add(:name,:invalid),
  92=>x.parts.each{},93=>Item.all.each{},7=>ctrl.head(:ok)
}
[nil,false,true].zip([98,96,100]).each do |v,n|
  more[n]=v.blank?
  more[n+1]=v.present?
end
probe_keys=JSON.parse(File.read("probe_keys.json"))
more.each do |n,v|
  name=probe_keys.fetch(n.to_s)
  n=c.index { _1["name"]==name }
  next unless n
  n+=1
  rows["Contract.#{n}.#{name}"]=v.class.name
end
rows.merge!({"attribute.writer"=>x.public_send(:name=,"b").class.name,
 "Unsaved"=>Item.new.name.class.name,"unsaved.to_param"=>Item.new.to_param.class.name,
 "record.constructors"=>Item.new.class.name,"query.associations"=>x.parts.class.name,
 "association.ids"=>x.part_ids.class.name,"enum.mapping"=>Item.states.class.name,
 "enum.predicate"=>x.low?.class.name,"attribute.cast"=>Item.new(flag:"0").flag.class.name,
 "query.columns"=>Item.pluck(:id).class.name,"query.batch"=>Item.find_each.class.name,
 "scope.extension"=>Item.grouped.class.name})
File.write("observations.json",JSON.pretty_generate(rows))
puts "observations #{rows.size}"
