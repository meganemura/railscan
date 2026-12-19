# frozen_string_literal: true
require "digest"
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
custom = JSON.parse(File.read(ARGV.first))
facts = JSON.parse(File.read(".sigfactory/facts.json")).fetch("models").flat_map do |m|
  m.fetch("attributes").map do |attr|
    match = custom.select { _1["model"] == m["name"] && _1["column"] == attr["name"] }
    raise if match.size > 1
    match.first || {"model"=>m["name"],"column"=>attr["name"],"adapter"=>attr["type"]}
  end
end
rows = facts.map do |fact|
  model = fact.fetch("model").constantize
  model.define_attribute_methods
  col = fact.fetch("column")
  type = model.type_for_attribute(col)
  actual = type.class.name
  sql = model.columns_hash.fetch(col).sql_type
  if fact["path"]
    raise unless sql == fact["sql"]
    raise unless Digest::SHA256.file(fact["path"]).hexdigest == fact["sha"]
    raise if fact["reader"] && type.public_send(fact["reader"]).name != fact["reads"]
  end
  selector = "#{col}_for_database"
  method = model.instance_method(selector)
  serialize = type.method(:serialize)
  owner = method.owner
  known = owner == model.send(:generated_attribute_methods) ||
    (owner == ActiveRecord::AttributeMethods::PrimaryKey && col == "id" && model.primary_key == col)
  file,line = serialize.source_location
  inner = case actual
          when "ActiveRecord::Enum::EnumType", "ActiveRecord::Type::Serialized" then type.subtype.class.name
          when "ActiveModel::Attributes::Normalization::NormalizedValueType" then type.cast_type.class.name
          end
  enum = model.defined_enums[col]
  samples = case actual
            when "ActiveRecord::Enum::EnumType" then [nil,*enum.keys,*enum.values,*enum.keys.map(&:to_sym)]
            when "ActiveRecord::Type::Serialized","ActiveRecord::Type::Json" then [nil,{},{"a"=>1}]
            when "ActiveRecord::Type::Date", "ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter"
              [nil,Date.new(2026,12,18),"2026-12-18",41]
            else [nil,41,"41",Object.new]
            end
  samples << fact["reads"].constantize.new(41) if fact["tag"] == "integer"
  trials = samples.map do |input|
    record = model.new
    begin
      record.public_send("#{col}=",input)
    rescue TypeError,ArgumentError => e
      next [input.class.name,nil,"raises #{e.class}"]
    end
    raw = record.public_send("#{col}_before_type_cast")
    result = begin
      record.public_send(selector).class.name
    rescue TypeError,ArgumentError => e
      "raises #{e.class}"
    end
    [input.class.name,raw.class.name,result]
  end
  {fact:,actual:,inner:,enum:,sql:,selector:,owner:owner.name,known:,serializer:serialize.owner.name,
   file:file&.delete_prefix("#{Rails.root}/"),line:,trials:}
end
File.write(ARGV[1],JSON.pretty_generate({rails:Rails.version,rows:}))
p rows.map { _1.values_at(:serializer,:known,:file,:line) }.uniq
p rows.flat_map { _1[:trials] }.uniq
