# frozen_string_literal: true
require "digest"
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
data = JSON.parse(File.read(ARGV.first))
rows = data.flat_map do |fact|
  model = fact.fetch("model").constantize
  model.define_attribute_methods
  col = fact.fetch("column")
  adapter = model.type_for_attribute(col)
  raise unless adapter.class.name == fact["adapter"] && model.columns_hash.fetch(col).sql_type == fact["sql"]
  raise unless Digest::SHA256.file(fact["path"]).hexdigest == fact["sha"]
  if fact["reader"]
    raise unless adapter.public_send(fact["reader"]).name == fact["reads"]
  end
  one = %W[#{col}_was #{col}_previously_was #{col}_before_last_save #{col}_in_database]
  pair = %W[#{col}_change #{col}_previous_change #{col}_change_to_be_saved saved_change_to_#{col}]
  (one + pair).map do |name|
    method = model.instance_method(name)
    family = model.ancestors.select { |a| a.is_a?(Class) && a <= ActiveRecord::Base }
    generated = family.find { _1.send(:generated_attribute_methods) == method.owner }
    provider = generated && generated.type_for_attribute(col)
    admitted = provider && provider == adapter && (!fact["reader"] || provider.public_send(fact["reader"]) == adapter.public_send(fact["reader"]))
    {fact:,name:,primary:model.primary_key,owner:method.owner.name,provider:(generated.name if admitted),pair:pair.include?(name)}
  end
end
File.write(ARGV[1],JSON.pretty_generate({rails:Rails.version,rows:}))
File.open(ARGV[2],"w") do |file|
  file.puts "class HistoryProbes"
  rows.each_with_index { |r,i| file.puts "  def probe_#{i} = #{r[:fact]['model']}.new.#{r[:name]}" }
  file.puts "end"
end
p rows.group_by { _1[:provider] }.transform_values(&:length)
