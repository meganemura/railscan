# frozen_string_literal: true

require "test_helper"
require "hegel"

# Facts drawn from parts, with the names a database allows and Ruby does
# not, are written as RBS. Whatever the parts, the RBS parses, every column
# a keyword can name is a condition, every column is an order, and the
# facts survive JSON.
class SignaturesPropertyTest < Minitest::Test
  include Hegel::Syntax::Methods

  SETTINGS = { test_cases: 200, seed: 5 }.freeze

  # Names a column or an association can carry: RBS keywords, Ruby
  # keywords, and names Ruby cannot call bare.
  ODD_NAMES = ["id", "end", "class", "type", "self", "nil", "in", "out", "untyped", "void", "bool", "interface",
               "Name", "first name", "2fa", "e-mail", "total?", "x!", "_hidden"].freeze
  MODELS = %w[Order LineItem Shop::Note Box].freeze
  TYPES = ["::Integer", "::String", "bool", %("a" | "b c"), "::ActiveSupport::TimeWithZone",
           "::Order::Id | ::Integer | ::String", "::Array[::String]"].freeze

  def odd_name = one_of(sampled_from(ODD_NAMES), from_regex("[a-z][a-z0-9_]{0,5}"))

  def attribute(tc, attribute_name)
    reads = tc.draw(optional(sampled_from(TYPES)))
    writes = reads && tc.draw(sampled_from(TYPES))
    Railscan::Facts::Attribute.new(name: attribute_name, null: tc.draw(booleans), reads: reads, writes: writes,
                                  type: "ActiveModel::Type::Value", untyped: reads ? nil : "a type railscan does not know")
  end

  def association(tc, association_name, models)
    macro = tc.draw(sampled_from(%w[belongs_to has_one has_many has_and_belongs_to_many]))
    collection = %w[has_many has_and_belongs_to_many].include?(macro)
    Railscan::Facts::Association.new(name: association_name, macro: macro, model: tc.draw(optional(sampled_from(models))),
                                    foreign_key: "#{association_name}_id", optional: tc.draw(booleans), scoped: tc.draw(booleans),
                                    collection: collection, ids: collection ? "#{association_name}_ids" : nil)
  end

  def enum(tc, attribute_name)
    Railscan::Facts::Enum.new(attribute: attribute_name, plural: "#{attribute_name}s",
                             values: tc.draw(arrays(sampled_from(["paid", "b c", "end", "x-y"]), min_size: 1, max_size: 3, unique: true)),
                             prefix: tc.draw(optional(sampled_from(%w[is status]))), suffix: tc.draw(optional(just("now"))),
                             scopes: tc.draw(booleans), instance_methods: tc.draw(booleans))
  end

  def model(tc, model_name, models)
    names = tc.draw(arrays(odd_name, min_size: 1, max_size: 6, unique: true))
    attributes = names.map { attribute(tc, _1) }
    associations = tc.draw(arrays(odd_name, max_size: 3, unique: true)).map { association(tc, _1, models) }
    key = tc.draw(one_of(optional(sampled_from(names)), just(names.first(2))))
    Railscan::Facts::Model.new(
      name: model_name, superclass: tc.draw(sampled_from(%w[ActiveRecord::Base ApplicationRecord])),
      table: model_name.downcase.tr(":", "_"), primary_key: key, path: "app/models/#{model_name.downcase}.rb",
      attributes: attributes, aliases: {}, associations: associations,
      enums: tc.draw(booleans) ? [enum(tc, names.last)] : [], scopes: tc.draw(arrays(odd_name, max_size: 2, unique: true)),
      accessors: tc.draw(arrays(odd_name, max_size: 2, unique: true)),
      untyped: attributes.select(&:untyped).map { Railscan::Facts::Untyped.new(subject: "attribute #{_1.name}", reason: _1.untyped.to_s, fix: nil) }
    )
  end

  def draw_facts(tc)
    names = tc.draw(arrays(sampled_from(MODELS), min_size: 1, max_size: 3, unique: true))
    Railscan::Facts.new(
      rails: "8.1.4.1", inputs: Railscan::Inputs.new(digest: "0" * 64, files: { "db/schema.rb" => "1" * 64 }),
      abstract_classes: [Railscan::Facts::AbstractClass.new(name: "ApplicationRecord", superclass: "ActiveRecord::Base")],
      models: names.map { model(tc, _1, names) }
    )
  end

  # The keywords and the symbol literals of one class method's overloads.
  def keywords_and_symbols(text, model_name, method)
    decl = RBS::Parser.parse_signature(text)[2].find { _1.name.to_s == "::#{model_name}" }
    member = decl.members.find { _1.is_a?(RBS::AST::Members::MethodDefinition) && _1.singleton? && _1.name == method }
    types = member.overloads.map { _1.method_type.type }
    keywords = types.flat_map { _1.optional_keywords.keys.map(&:to_s) }
    rest = types.filter_map { _1.rest_positionals&.type }
    symbols = rest.flat_map { _1.is_a?(RBS::Types::Union) ? _1.types : [_1] }.grep(RBS::Types::Literal).map { _1.literal.to_s }
    [keywords, symbols]
  end

  def test_the_signatures_of_any_facts_parse
    Hegel.test(**SETTINGS) do |tc|
      Railscan::Signatures.of(draw_facts(tc)).each do |path, text|
        RBS::Parser.parse_signature(text)
      rescue RBS::ParsingError => e
        flunk "#{path}: #{e.message}\n#{text}"
      end
    end
  end

  def test_every_column_is_a_condition_keyword_and_an_order_literal
    Hegel.test(**SETTINGS) do |tc|
      facts = draw_facts(tc)
      signatures = Railscan::Signatures.of(facts)
      facts.models.each do |model|
        text = signatures.fetch(Railscan::Signatures.path_of(model.name))
        where, = keywords_and_symbols(text, model.name, :where)
        _, order = keywords_and_symbols(text, model.name, :order)
        model.attributes.each do |attribute|
          assert_includes where, attribute.name, model.name if attribute.name.match?(Railscan::Signatures::KEYWORD)
          assert_includes order, attribute.name, model.name
        end
      end
    end
  end

  def test_facts_round_trip_through_json
    Hegel.test(**SETTINGS) do |tc|
      facts = draw_facts(tc)
      assert_equal facts, Railscan::Facts.parse(facts.to_json)
    end
  end
end
