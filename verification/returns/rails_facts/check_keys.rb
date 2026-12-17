# frozen_string_literal: true

# Read only. Project two distinct SQL literals into a normal persisted row
# through the app's own ActiveRecord type map, without creating any records.
require "json"
raise unless Rails.env.test?
observations = []
JSON.parse(File.read(ARGV.fetch(0))).each do |owner, facts|
  pk = facts["primary_key"]
  next unless String === pk && pk != "id" && facts["columns"].include?("id")
  model = owner.constantize
  adapter = model.type_for_attribute(pk)
  next unless adapter.type == :string && model.columns_hash.fetch("id").type == :integer
  record = model.instantiate("id" => 19, pk => "opaque")
  raise unless record.id == "opaque" && record.read_attribute_before_type_cast("id") == 19
  observations << {owner:, pk:, reader: record.id.class.name, database: model.columns_hash.fetch("id").type}
end
p observations
