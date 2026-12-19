# frozen_string_literal: true
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
types = ActiveRecord::Base.descendants.filter_map do |model|
  next if model.abstract_class? || !model.table_exists?
  type = model.type_for_attribute(model.primary_key)
  type if type.respond_to?(:id_class)
end
raise unless types.map(&:id_class).uniq.size >= 2
pairs = types.product(types).map do |a,b|
  value = a.id_class[8]
  raise unless a.deserialize(8).instance_of?(a.id_class)
  begin
    cast = b.cast(value)
    raise unless a.id_class == b.id_class && cast.equal?(value)
    :accepted
  rescue TypeError => e
    raise unless a.id_class != b.id_class && e.message.include?(value.inspect)
    :rejected
  end
end
p [types.map { _1.id_class.name },pairs.tally]
