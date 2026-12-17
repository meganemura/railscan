# frozen_string_literal: true

# Exercise calculated relation shapes on a disposable test boot only.
require "json"
raise "test fixture required" unless Rails.env.test?
Rails.application.eager_load!
data = JSON.parse(File.read(ARGV.fetch(0)))
rows = data.fetch("rows")
probes = []
rows.each do |row|
  next unless row["kind"] == "calculation" && row["type"] && row["name"] == "count"
  domain = row.fetch("deps").first
  next unless domain["model"]
  klass = domain.fetch("model").constantize
  keys = domain.fetch("keys")
  next unless klass < ActiveRecord::Base && keys.all? { klass.column_names.include?(_1) }
  relation = klass.unscoped.where("1=0")
  relation = relation.group(*keys.map(&:to_sym)) if keys.any?
  value = relation.count
  expected = keys.empty? ? 0 : {}
  raise "wrong shape" unless expected == value
  probes << {site: row["site"], expected:, model: klass.name, keys:, observed: value.class.name}
end
products = JSON.parse(File.read(File.join(File.dirname(ARGV.first),"products.json")))
products.each do |product|
  next if product["held"]
  klass = product.fetch("owner").constantize
  keys = klass.members
  raise unless klass.superclass == Data && keys.map(&:to_s) == product["fields"]
  args = keys.map { Object.new }
  [klass.new(*args), klass[**keys.zip(args).reverse.to_h]].each do |value|
    raise unless keys.each_with_index.all? { |k,i| value.public_send(k).equal?(args[i]) }
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate({probes:,products: products.size})) }
p probes.map { _1[:observed] }.tally
