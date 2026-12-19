# frozen_string_literal: true
require "factory_bot"
require "json"
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
FactoryBot.define do
  factory :shipment, class: "Tracking::Shipment" do
    number { "present" }
  end
end
class ShipmentRead
  include FactoryBot::Syntax::Methods
  def consume(key) = key
  def probe
    consume(create(:shipment).id)
    consume(create(:shipment) { |x| x[:id] = nil }.id)
    consume(Tracking::Shipment.find_by!(number: "present").id)
    consume(create(:shipment) { |x| x.define_singleton_method(:id) { :foreign } }.id)
  end
end
load ARGV.fetch(0)
class Recorder < ShipmentRead
  def consume(key)
    (@seen ||= []) << key.class.name
  end
end
normal = Recorder.new.probe
Tracking::Shipment.after_find { |x| x[:id] = nil }
changed = Recorder.new.probe
raise unless normal == %w[Integer NilClass Integer Symbol] && changed == %w[Integer NilClass NilClass Symbol]
File.write(ARGV.fetch(1), JSON.generate([normal,changed]))
