# frozen_string_literal: true
require "json"
abort unless ENV["RAILS_ENV"] == "test" && ENV["DATABASE_URL"] == "sqlite3::memory:"
require File.expand_path("config/environment")
abort unless ActiveRecord::Base.connection_db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
models = JSON.parse(File.read(".sigfactory/facts.json")).fetch("models")
data = models.map do |m|
  model = m.fetch("name").constantize
  model.define_attribute_methods
  {owner:model.name,key:model.primary_key,reader:model.instance_method(:id).owner.name,
    codec:model.type_for_attribute(model.primary_key).class.name}
end
File.open(ARGV.fetch(0),"wx") { _1.write(JSON.pretty_generate(data)) }
