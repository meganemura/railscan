# frozen_string_literal: true

# Run in an isolated Rails research boot. Capture scope shape, never execute count.
require "json"
require "digest"
ledger = JSON.parse(File.read(ARGV.fetch(0)))
raise "boot required" unless ledger["mode"] == "boot"
rows = ledger["rows"].filter_map do |row|
  next unless row["kind"] == "association" && row["type"]&.end_with?("::ActiveRecord_Associations_CollectionProxy")
  owner,name = row.values_at("owner","name")
  site = row.fetch("site")
  next unless Digest::SHA256.file(Rails.root.join(site.fetch("path"))).hexdigest == site.fetch("sha")
  klass = owner.constantize
  ref = klass.reflect_on_association(name)
  next unless ref && ref.collection? && !ref.scope && !ref.options[:through]
  next unless klass.instance_method(name).owner == klass.send(:generated_association_methods)
  next unless ref.klass.name == row["deps"].first
  scope = klass.new.association(name).scope
  {owner:,name:,target:ref.klass.name,groups:scope.group_values.length,site:row["site"],rails:Rails.version,
   assumes:"ordinary collection dispatch, stable default scope and no ambient scoping",verified:false}
end
File.write(ARGV.fetch(1),JSON.pretty_generate(rows))
