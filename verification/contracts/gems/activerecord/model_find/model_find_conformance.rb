# frozen_string_literal: true

# Runs each case that ModelFind.lean prints through `find` on a model of
# its own, with and without a default scope, then the kinds of value the
# signature names, and stops when one differs from the model. Its rows are
# in a table it makes.

require_relative "../../../conformance"

Contracts::Conformance.run("model_find", database: :memory) do |check|
  require "action_controller"
  require "date"
  require "stringio"

  check.table(:found_parcels) { |t| t.string :label }

  class FoundParcel < ActiveRecord::Base
  end

  # With a default scope the class's own `find` hands every call to the
  # relation's, so the cases run on both paths.
  class ScopedParcel < ActiveRecord::Base
    self.table_name = "found_parcels"
    default_scope { where.not(label: nil) }
  end

  first = FoundParcel.create!(label: "first")
  second = FoundParcel.create!(label: "second")
  # The model's rows are 1 and 2, and 3 is an id with no row.
  ids = { 1 => first.id, 2 => second.id, 3 => second.id + 1000, nil => nil }
  calls = {
    "one present" => [1], "one missing" => [3], "one nil" => [nil],
    "list empty" => [[]], "list present" => [[1, 2]], "list single" => [[1]], "list repeated" => [[1, 1]],
    "list padded" => [[1, nil]], "list missing" => [[1, 3]], "list nils" => [[nil]],
    "many present" => [1, 2], "many repeated" => [1, 1], "many padded" => [1, nil],
    "many missing" => [1, 3], "many nils" => [nil, nil],
    "block kept" => 2, "block none" => 3
  }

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

    check.cases(calls, on: model) do |key, given|
      if key.start_with?("block")
        wanted = ids.fetch(given)
        shape.call(check.observing { model.find { _1.id == wanted } })
      else
        arguments = given.map { |value| value.is_a?(Array) ? value.map { ids.fetch(_1) } : ids.fetch(value) }
        shape.call(check.observing { model.find(*arguments) })
      end
    rescue ActiveRecord::RecordNotFound
      "raised"
    end

    # The kinds of one value that the signature takes. Whatever the kind, a
    # value that is not a list gives one record or raises, and never a list.
    parameters = ActionController::Parameters.new(id: first.id.to_s, ids: [first.id.to_s, second.id.to_s], nested: { id: first.id.to_s })
    scalars = [first.id.to_s, first.id.to_s.to_sym, first.id.to_f, true, false, Date.new(2024, 1, 1), Time.utc(2024, 1, 1),
               StringIO.new(first.id.to_s), parameters[:id], parameters[:nested], parameters[:absent]]
    scalars.each do |value|
      raise "A parameter value was a list" if value.is_a?(Array)
      check.holds("#{model}.find of a #{value.class} gives one record or raises") do
        found = begin
          check.observing { model.find(value) }
        rescue StandardError
          next true
        end
        shape.call(found) == "record"
      end
    end
    check.holds("a string id finds its row") { check.observing { model.find(first.id.to_s) } == first.becomes(model) }
    # A list read from the request's parameters is a plain list.
    check.holds("a list parameter is a plain list") { parameters[:ids].instance_of?(Array) }
    check.holds("a list parameter gives a list") { shape.call(check.observing { model.find(parameters[:ids]) }) == "records 2" }
    check.holds("a list of strings gives a list") { shape.call(check.observing { model.find([first.id.to_s]) }) == "records 1" }
  end
end
