require "active_record"
class RootModel < ActiveRecord::Base; end
first=RootModel.belongs_to(:parent,polymorphic:true)
class ChildModel < RootModel; end
second=ChildModel.has_many(:items)
third=ChildModel.has_many(:parts,through: :items)
fourth=ChildModel.has_one(:detail)
raise unless first.keys==[:parent] && second.keys==[:parent,:items] && fourth.equal?(ChildModel._reflections)
raise unless third[:parts].is_a?(ActiveRecord::Reflection::ThroughReflection)
raise unless fourth.all?{|k,v|Symbol===k && ActiveRecord::Reflection::AbstractReflection===v}
raise if ActiveRecord::Reflection::AssociationReflection===third[:parts]
fourth[:escaped]=Object.new
raise unless ChildModel.belongs_to(:owner)[:escaped].instance_of?(Object)
raise if RootModel._reflections.key?(:escaped)
p third.transform_values(&:class)
