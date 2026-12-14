# frozen_string_literal: true

# The contract of `find` on a model class whose key is the id column of
# its table: one value gives the record, a list gives a list, several
# values give the record or a list, and a block gives a record or nil.
# README.md beside this file says what it stands on.
#
# Boundary: this file reads the locked source and the report of the stages
# before it, and writes signatures. It loads no gem of the application;
# model_find_conformance.rb does.

require "rbs"
require_relative "../../../../web/portable_parameters"

module Contracts
  module ModelFind
    # Every stage that declares a model class or a method on one is before it.
    AFTER = "with_application"
    # model_find_conformance runs each Lean case through a model with and without a default scope.
    OBSERVED_BY = %w[model_find_conformance].freeze
    RUN_TIME_VALUES = {
      "ActiveRecord::Base.primary_key" =>
        "guarded: the contract types a model only when its table has the id column that create_table adds, and the schema stage keeps no model whose class body sets another key. A key that a module the model includes sets is an assumption, named in the report.",
      "ActiveRecord::Base.composite_primary_key?" =>
        "guarded: a table with the id column of create_table has a key of one column.",
      "ActiveRecord::Base.scope_attributes?" =>
        "free: with a default scope the class hands the call to the relation, and the conformance runs every case on both paths.",
      "ActiveRecord::StatementCache.unsupported_value?" =>
        "free: a value it names goes to the relation's find, which the model follows; the other path gives a record or raises.",
      "the rows of the table" => "argument"
    }.freeze
    FILES = {
      "activerecord" => {
        "lib/active_record/core.rb" => [
          "ActiveRecord::Core::ClassMethods#find: return super unless ids.length == 1",
          "ActiveRecord::Core::ClassMethods#find: return super if block_given? || primary_key.nil? || scope_attributes?",
          "ActiveRecord::Core::ClassMethods#find: return super if StatementCache.unsupported_value?(id)",
          "ActiveRecord::Core::ClassMethods#find: cached_find_by([primary_key], [id]) ||",
          "ActiveRecord::Core::ClassMethods#cached_find_by: r.first"
        ],
        "lib/active_record/relation/finder_methods.rb" => [
          "ActiveRecord::FinderMethods#find: return super if block_given?",
          "ActiveRecord::FinderMethods#find: find_with_ids(*args)",
          "ActiveRecord::FinderMethods#find_with_ids: return [] if first_item.is_a?(Array) && first_item.empty?",
          "ActiveRecord::FinderMethods#find_with_ids: ids = first_item if expects_array",
          "ActiveRecord::FinderMethods#find_with_ids: ids = ids.compact.uniq",
          "ActiveRecord::FinderMethods#find_with_ids: expects_array ? [ result ] : result",
          "ActiveRecord::FinderMethods#find_with_ids: find_some(ids)",
          "ActiveRecord::FinderMethods#find_one: record = relation.take",
          "ActiveRecord::FinderMethods#find_one: raise_record_not_found_exception!(id, 0, 1) unless record",
          "ActiveRecord::FinderMethods#find_some: return find_some_ordered(ids) unless order_values.present?",
          "ActiveRecord::FinderMethods#find_some: result = relation.to_a",
          "ActiveRecord::FinderMethods#find_some_ordered: result = relation.records",
          "ActiveRecord::FinderMethods#find_some_ordered: result.in_order_of(:id, ids.map { |id| cast_primary_key(id) })"
        ]
      }
    }.freeze

    # One value that is not a list. nil is among them: `find(nil)` raises,
    # so the result is still the record whenever there is one.
    ID = "::Integer | ::String | nil"
    SCALAR = "::ActionController::scalar_parameter"
    RAW = "::ActionController::parameter_value"

    def self.sources(lock, cache) = PortableParameters.sources(lock, cache, files: FILES)

    # The overloads of a model. With the aliases of the parameter
    # contract in the signatures, a permitted scalar is one value, and a
    # raw read of the parameters is one value or a list, so its result is
    # the record or a list: `find(params[:id])` gives a list for `id[]=1`.
    #
    # The record is `instance`, not the model's name: a class that
    # inherits from the model inherits these lines, and its `find` gives
    # its own records.
    def self.overloads(parameters:)
      one = "instance"
      many = "::Array[instance]"
      rows = ["(#{ID}) -> #{one}"]
      rows << "(#{SCALAR}) -> #{one}" if parameters
      rows << "(::Array[#{ID}]) -> #{many}"
      rows << "(#{ID}, #{ID}, *(#{ID})) -> (#{one} | #{many})"
      rows << "() { (#{one}) -> boolish } -> #{one}?"
      rows << "(#{RAW}) -> (#{one} | #{many})" if parameters
      rows
    end

    # The names the signatures so far declare, and the model classes that
    # already declare a `find` of their own.
    def self.declared(text)
      aliases = []
      finders = []
      RBS::Parser.parse_signature(text).last.each do |declaration|
        case declaration
        when RBS::AST::Declarations::Module
          declaration.members.grep(RBS::AST::Declarations::TypeAlias).each { aliases << "#{declaration.name}::#{_1.name}" }
        when RBS::AST::Declarations::Class
          found = declaration.members.any? { _1.is_a?(RBS::AST::Members::MethodDefinition) && _1.name == :find && _1.kind != :instance }
          finders << declaration.name.to_s.delete_prefix("::") if found
        end
      end
      [aliases, finders.uniq]
    end

    # Why a model keeps the untyped `find`, or nil when the contract types it.
    def self.left(model, finders)
      id = model.fetch(:columns).find { _1[:name] == "id" }
      return "its table has no id column that create_table adds" unless id && id[:implicit]
      return "its id column stays untyped: #{id[:reason]}" unless id[:type]
      # An id of a class of the application's own is cast by code of the
      # application, which the reviewed methods do not cover.
      return "its id is #{id[:type]}, not a plain integer" unless id[:type] == "::Integer?"
      "a signature before this contract declares its find" if finders.include?(model.fetch(:owner))
    end

    # A small class that calls `find` of the first typed model in each
    # form, with the result it gives and with one it does not give. The
    # class that inherits from the model shows that its records are its own.
    def self.probe(signature, report)
      owner = report[:models]&.first or return 0
      parameters = report[:parameters]
      ruby = <<~RUBY
        class ModelFindProbeKind < #{owner}
          def only_here = 1
        end
        class ModelFindProbe
          def one(id) = #{owner}.find(id)
          def text = #{owner}.find("1")
          def list(ids) = #{owner}.find(ids)
          def many(a, b) = #{owner}.find(a, b)
          def kept = #{owner}.find { true }
          def kind = ModelFindProbeKind.find(1).only_here
          def wrong_list(ids) = #{owner}.find(ids)
          def wrong_many(a, b) = #{owner}.find(a, b)
          def wrong_kept = #{owner}.find { true }
          def wrong_value = #{owner}.find(Object.new)
          #{"def raw(p) = #{owner}.find(p[:id])\n  def wrong_raw(p) = #{owner}.find(p[:id])\n  def scalar(p) = #{owner}.find(p.expect(:id))" if parameters}
        end
      RUBY
      rbs = <<~RBS
        class ModelFindProbeKind < ::#{owner}
          def only_here: () -> ::Integer
        end
        class ModelFindProbe
          def one: (::Integer) -> ::#{owner}
          def text: () -> ::#{owner}
          def list: (::Array[::Integer]) -> ::Array[::#{owner}]
          def many: (::Integer, ::Integer) -> (::#{owner} | ::Array[::#{owner}])
          def kept: () -> ::#{owner}?
          def kind: () -> ::Integer
          def wrong_list: (::Array[::Integer]) -> ::#{owner}
          def wrong_many: (::Integer, ::Integer) -> ::Array[::#{owner}]
          def wrong_kept: () -> ::#{owner}
          def wrong_value: () -> ::#{owner}
          #{"def raw: (::ActionController::Parameters) -> (::#{owner} | ::Array[::#{owner}])\n  def wrong_raw: (::ActionController::Parameters) -> ::#{owner}\n  def scalar: (::ActionController::Parameters) -> ::#{owner}" if parameters}
        end
      RBS
      errors = Portable.measure({ "app/model_find_probe.rb" => ruby }, signature + rbs)[:diagnostics]
      expected = [[11, "Ruby::MethodBodyTypeMismatch"], [12, "Ruby::MethodBodyTypeMismatch"], [13, "Ruby::MethodBodyTypeMismatch"],
                  [14, "Ruby::UnresolvedOverloading"]]
      expected << [16, "Ruby::MethodBodyTypeMismatch"] if parameters
      raise "Unexpected find diagnostics #{errors}" unless errors.map { _1.values_at(:line, :id) }.sort == expected
      expected.size
    end

    def self.render(run)
      text = run.text
      models = run.report.fetch(:models)
      return [text, { models: [] }] if models.empty?
      # A `find` that the application defines on a class or in a module can
      # answer for a model in place of Active Record's. Which model it
      # answers for is a question of dispatch, so one such def keeps every
      # model untyped.
      own = run.files.select { |path, source| path.start_with?("app/", "lib/") && source.match?(/^\s*def (?:self\.)?find\b/) }.keys
      return [text, { models: [], unresolved: "the application defines a find of its own in #{own.join(", ")}" }] unless own.empty?
      sources = sources(run.lock, run.cache)
      return [text, { models: [], unresolved: "missing matching Active Record source" }] unless sources
      aliases, finders = declared(text)
      parameters = [SCALAR, RAW].all? { aliases.include?(_1) }
      left = models.to_h { [_1.fetch(:owner), left(_1, finders)] }.compact
      typed = models.map { _1.fetch(:owner) } - left.keys
      signatures = typed.map do |owner|
        "class ::#{owner}\n  def self.find: #{overloads(parameters:).join("\n                | ")}\nend\n"
      end.join
      [text + signatures, { models: typed, left:, parameters:, sources:,
         assumptions: ["no module that a typed model includes or extends sets another primary key or defines find",
           "a typed model's table has the columns of the schema file"] }]
    end
  end
end
