# frozen_string_literal: true

# Runs each case that ModelFind.lean prints through `find` on a model of
# its own, with and without a default scope, then the kinds of value the
# signature names, and stops when one differs from the model. It runs in
# the root of a booted application, as every conformance of a folder
# contract does. Its rows are in a database in memory, in a table it makes.

ENV["DATABASE_URL"] = "sqlite3::memory:"
require File.expand_path("config/environment")
require "action_controller"
require "date"
require "stringio"

raise "The conformance needs a database in memory" unless ActiveRecord::Base.connection_db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define { create_table(:found_parcels) { |t| t.string :label } }

class FoundParcel < ActiveRecord::Base
end

# With a default scope the class's own `find` hands every call to the
# relation's, so the cases run on both paths.
class ScopedParcel < ActiveRecord::Base
  self.table_name = "found_parcels"
  default_scope { where.not(label: nil) }
end

observe = defined?(RunEvidence) ? RunEvidence.method(:observing) : ->(&block) { block.call }

first = FoundParcel.create!(label: "first")
second = FoundParcel.create!(label: "second")
# The model's rows are 1 and 2, and 3 is an id with no row.
ids = { 1 => first.id, 2 => second.id, 3 => second.id + 1000, nil => nil }
calls = {
  "one present" => [1], "one missing" => [3], "one nil" => [nil],
  "list empty" => [[]], "list present" => [[1, 2]], "list single" => [[1]], "list repeated" => [[1, 1]],
  "list padded" => [[1, nil]], "list missing" => [[1, 3]], "list nils" => [[nil]],
  "many present" => [1, 2], "many repeated" => [1, 1], "many padded" => [1, nil],
  "many missing" => [1, 3], "many nils" => [nil, nil]
}
blocks = { "block kept" => 2, "block none" => 3 }

count = 0
[FoundParcel, ScopedParcel].each do |model|
  shape = lambda do |result|
    case result
    when model then "record"
    when Array
      raise "A list held #{result.map(&:class).uniq}" unless result.all?(model)
      "records #{result.size}"
    when nil then "nil"
    else raise "find gave a #{result.class}"
    end
  end
  seen = []
  File.foreach(ARGV.fetch(0)) do |line|
    form, name, *expected = line.split
    key = "#{form} #{name}"
    actual = if form == "block"
               wanted = ids.fetch(blocks.fetch(key))
               shape.call(observe.call { model.find { _1.id == wanted } })
             else
               arguments = calls.fetch(key).map { |value| value.is_a?(Array) ? value.map { ids.fetch(_1) } : ids.fetch(value) }
               begin
                 shape.call(observe.call { model.find(*arguments) })
               rescue ActiveRecord::RecordNotFound
                 "raised"
               end
             end
    raise "#{model} #{key}: #{actual}, and the model says #{expected.join(" ")}" unless actual == expected.join(" ")
    seen << key
    count += 1
  end
  raise "The cases differ: #{seen.sort}" unless seen.sort == (calls.keys + blocks.keys).sort

  # The kinds of one value that the signature takes. Whatever the kind, a
  # value that is not a list gives one record or raises, and never a list.
  parameters = ActionController::Parameters.new(id: first.id.to_s, ids: [first.id.to_s, second.id.to_s], nested: { id: first.id.to_s })
  scalars = [first.id.to_s, first.id.to_s.to_sym, first.id.to_f, true, false, Date.new(2024, 1, 1), Time.utc(2024, 1, 1),
             StringIO.new(first.id.to_s), parameters[:id], parameters[:nested], parameters[:absent]]
  scalars.each do |value|
    raise "A parameter value was a list" if value.is_a?(Array)
    result = begin
      shape.call(observe.call { model.find(value) })
    rescue StandardError
      "raised"
    end
    raise "#{model} find(#{value.class}): #{result}" unless %w[record raised].include?(result)
    count += 1
  end
  raise "A string id did not find its row" unless observe.call { model.find(first.id.to_s) } == first.becomes(model)
  # A list read from the request's parameters is a plain list.
  raise "A list parameter was a #{parameters[:ids].class}" unless parameters[:ids].instance_of?(Array)
  raise "A list parameter gave no list" unless shape.call(observe.call { model.find(parameters[:ids]) }) == "records 2"
  raise "A list of strings gave no list" unless shape.call(observe.call { model.find([first.id.to_s]) }) == "records 1"
  count += 3
end
puts "#{count} find cases matched Active Record"
