# frozen_string_literal: true

# Holds the generator of the `find` contract to its own rules, on made-up
# models: which model it types, why it leaves another, and when it types
# none. What `find` gives is not tested here: the Lean model, the
# conformance, and the certificate hold that.

require "minitest/autorun"
require_relative "../../../contracts"
require_relative "model_find"

class ModelFindTest < Minitest::Test
  FIND = Contracts::ModelFind

  ALIASES = <<~RBS
    module ::ActionController
      type scalar_parameter = ::String | ::Symbol | ::Numeric | bool
      type parameter_value = scalar_parameter | ::ActionController::Parameters | ::Array[::Object] | nil
    end
    class ::ActionController::Parameters
    end
  RBS

  def model(owner, id: { name: "id", implicit: true, type: "::Integer?" })
    { owner:, columns: [id, { name: "label", type: "::String?" }].compact }
  end

  def run_of(models, files: {}, text: "")
    Contracts::Run.new(root: nil, files:, lock: "", cache: nil, output: nil, folder: nil, report: { models: }, text:)
  end

  def test_the_overloads_are_one_method_that_names_no_class
    [true, false].each do |parameters|
      text = "class ::Parcel\n  def self.find: #{FIND.overloads(parameters:).join(" | ")}\nend\n"
      find = RBS::Parser.parse_signature(text).last.first.members.first
      assert_equal [:find, :singleton], [find.name, find.kind]
      refute_includes text.sub("class ::Parcel", ""), "Parcel"
    end
  end

  def test_the_overloads_read_the_parameter_aliases_only_when_they_are_declared
    refute FIND.overloads(parameters: false).join.include?("ActionController")
    with = FIND.overloads(parameters: true) - FIND.overloads(parameters: false)
    assert_equal 2, with.size
    assert with.all? { _1.include?("::ActionController::") }
  end

  def test_the_signatures_so_far_say_which_aliases_and_finds_there_are
    written = Contracts::Written.new("#{ALIASES}class ::Parcel\n  def self.find: (::Integer) -> ::Parcel\nend\nclass ::Order\n  def find: () -> nil\nend\n")
    assert written.alias?("::ActionController::scalar_parameter")
    refute written.alias?("::ActionController::other")
    assert_equal ["Parcel"], written.declaring(:find, :singleton)
  end

  def test_a_model_is_left_for_a_reason
    assert_nil FIND.left(model("Parcel"), [])
    assert_match(/no id column/, FIND.left(model("Parcel", id: nil), []))
    assert_match(/no id column/, FIND.left(model("Parcel", id: { name: "id", type: "::Integer?" }), []))
    assert_match(/explicit model definition/, FIND.left(model("Parcel", id: { name: "id", implicit: true, type: nil, reason: "explicit model definition" }), []))
    assert_equal "its id is ::Parcel::Id?, not a plain integer", FIND.left(model("Parcel", id: { name: "id", implicit: true, type: "::Parcel::Id?" }), [])
    assert_match(/declares its find/, FIND.left(model("Parcel"), ["Parcel"]))
  end

  def test_an_application_with_no_model_gets_its_signatures_back
    assert_equal ["class ::Shop\nend\n", { models: [] }], FIND.render(run_of([], text: "class ::Shop\nend\n"))
  end

  def test_a_find_of_the_applications_own_keeps_every_model_untyped
    files = { "app/models/concerns/sluggable.rb" => "module Sluggable\n  def self.find(slug) = nil\nend\n",
              "test/models/parcel_test.rb" => "def find(id) = id\n" }
    text, report = FIND.render(run_of([model("Parcel")], files:, text: "class ::Parcel\nend\n"))
    assert_equal "class ::Parcel\nend\n", text
    assert_equal [], report[:models]
    assert_equal "the application defines a find of its own in app/models/concerns/sluggable.rb", report[:unresolved]
  end
end
