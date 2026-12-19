# frozen_string_literal: true
# rails runner in an already-generated isolated copy
require "digest"
require "json"
source = Rails.root.join(".sigfactory/facts.json")
facts = JSON.parse(source.read)
entries = facts.fetch("models").filter_map do |m|
  klass = m.fetch("name").safe_constantize
  next unless klass.is_a?(Class) && klass < ActiveRecord::Base
  {name:klass.name,defaults:klass.default_scopes?,where_owner:klass.method(:where).owner.name,
    count_owner:klass.default_scopes? ? nil : klass.all.method(:count).owner.name,version:ActiveRecord.version.to_s}
end
File.open(ENV.fetch("COUNT_BOOT"),"wx") { _1.write(JSON.pretty_generate({facts:Digest::SHA256.file(source).hexdigest,entries:})) }
