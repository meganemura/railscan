# frozen_string_literal: true

# The contract of `find` on a model class whose key is the id column of
# its table. README.md beside this file says what it stands on.
#
# Boundary: this file reads the locked source and the report of the stages
# before it, and writes signatures. It loads no gem of the application;
# model_find_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class ModelFind < Contract
    about "`find` on a model class: one value gives the record, a list gives a list, " \
      "several values give the record or a list, and a block gives a record or nil."
    # Every stage that declares a model class or a method on one is before it.
    after "with_application"

    stands_on "activerecord", "lib/active_record/core.rb" => [
      "ActiveRecord::Core::ClassMethods#find: return super unless ids.length == 1",
      "ActiveRecord::Core::ClassMethods#find: return super if block_given? || primary_key.nil? || scope_attributes?",
      "ActiveRecord::Core::ClassMethods#find: return super if StatementCache.unsupported_value?(id)",
      "ActiveRecord::Core::ClassMethods#find: cached_find_by([primary_key], [id]) ||",
      "ActiveRecord::Core::ClassMethods#cached_find_by: r.first"
    ]
    stands_on "activerecord", "lib/active_record/relation/finder_methods.rb" => [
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
    at_run_time "ActiveRecord::Base.primary_key",
      guarded: "the contract types a model only when its table has the id column that create_table adds, and the schema stage keeps no model whose class body sets another key. A key that a module the model includes sets is an assumption of the report."
    at_run_time "ActiveRecord::Base.composite_primary_key?", guarded: "a table with the id column of create_table has a key of one column."
    at_run_time "ActiveRecord::Base.scope_attributes?",
      free: "with a default scope the class hands the call to the relation, and the conformance runs every case on both paths."
    at_run_time "ActiveRecord::StatementCache.unsupported_value?",
      free: "a value it names goes to the relation's find, which the model follows; the other path gives a record or raises."
    at_run_time "the rows of the table", :argument
    # It runs each Lean case through a model with and without a default scope.
    observed_by "model_find_conformance"
    assumes "no module that a typed model includes or extends sets another primary key or defines find",
      "a typed model's table has the columns of the schema file"

    # One value that is not a list. nil is among them: `find(nil)` raises,
    # so the result is still the record whenever there is one.
    ID = "::Integer | ::String | nil"
    SCALAR = "::ActionController::scalar_parameter"
    RAW = "::ActionController::parameter_value"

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

    def self.write(page)
      models = page.report.fetch(:models)
      page.note(models: [])
      return if models.empty?
      # A `find` that the application defines on a class or in a module can
      # answer for a model in place of Active Record's. Which model it
      # answers for is a question of dispatch, so one such def keeps every
      # model untyped.
      own = page.files.select { |path, source| path.start_with?("app/", "lib/") && source.match?(/^\s*def (?:self\.)?find\b/) }.keys
      page.stop("the application defines a find of its own in #{own.join(", ")}") unless own.empty?
      written = page.written
      parameters = [SCALAR, RAW].all? { written.alias?(_1) }
      left = models.to_h { [_1.fetch(:owner), left(_1, written.declaring(:find, :singleton))] }.compact
      typed = models.map { _1.fetch(:owner) } - left.keys
      typed.each { page.add("class ::#{_1}\n  def self.find: #{overloads(parameters:).join("\n                | ")}\nend\n") }
      page.note(models: typed, left:, parameters:)
    end

    # Each form with the result it gives and with one it does not give,
    # on the first typed model. The class that inherits from the model
    # shows that its records are its own.
    def self.examples(probe, report)
      owner = report[:models]&.first or return
      one, list = "::#{owner}", "::Array[::#{owner}]"
      probe.with(ruby: "class ModelFindProbeKind < #{owner}\n  def only_here = 1\nend\n",
        rbs: "class ModelFindProbeKind < #{one}\n  def only_here: () -> ::Integer\nend\n")
      probe.accepts "#{owner}.find(id)", id: "::Integer", as: one
      probe.accepts "#{owner}.find(\"1\")", as: one
      probe.accepts "#{owner}.find(ids)", ids: "::Array[::Integer]", as: list
      probe.accepts "#{owner}.find(a, b)", a: "::Integer", b: "::Integer", as: "(#{one} | #{list})"
      probe.accepts "#{owner}.find { true }", as: "#{one}?"
      probe.accepts "ModelFindProbeKind.find(1).only_here", as: "::Integer"
      probe.refuses "#{owner}.find(ids)", ids: "::Array[::Integer]", as: one
      probe.refuses "#{owner}.find(a, b)", a: "::Integer", b: "::Integer", as: list
      probe.refuses "#{owner}.find { true }", as: one
      probe.refuses "#{owner}.find(Object.new)", as: one, because: "Ruby::UnresolvedOverloading"
      return unless report[:parameters]
      probe.accepts "#{owner}.find(p[:id])", p: "::ActionController::Parameters", as: "(#{one} | #{list})"
      probe.accepts "#{owner}.find(p.expect(:id))", p: "::ActionController::Parameters", as: one
      probe.refuses "#{owner}.find(p[:id])", p: "::ActionController::Parameters", as: one
    end

    TYPE = ->(text) { RBS::Parser.parse_type(text) }
    ONE = [ID, SCALAR].map(&TYPE)
    LIST = TYPE.call("::Array[#{ID}]")
    RECORDS = TYPE.call("::Array[instance]")
    BLOCK = RBS::Parser.parse_method_type("() { (instance) -> boolish } -> void").block.type

    # Lean decides whether each result is the one its form gives. The two
    # sides come from two places: the overloads are decoded from the
    # written RBS, and the table of results is the Lean model's. A model
    # with no `find` in the RBS hands Lean no overload, and the checker
    # refuses a list that lacks a form.
    def self.certify(lean, report, signatures)
      report.fetch("models").each do |owner|
        finds = signatures.methods(owner, :find)
        raise "#{owner} declares find more than once" if finds.size > 1
        raise "#{owner}.find is not a method of the class alone" unless finds.all? { _1.kind == :singleton }
        lean.decide "accepts", lean.list(finds.flat_map(&:overloads).map { decoded(lean, _1.method_type) }), about: "#{owner}.find"
      end
    end

    # One overload as the Lean checker takes it. A type that is none the
    # contract writes goes to Lean as its own text, and Lean refuses it.
    def self.decoded(lean, written)
      function, block, rest = written.type, written.block, written.type.rest_positionals
      # The shape around the result, which no theorem speaks of. A change
      # here is a change of the contract, not of an application.
      plain = written.type_params.empty? && function.optional_positionals.empty? && function.trailing_positionals.empty? &&
        function.required_keywords.empty? && function.optional_keywords.empty? && function.rest_keywords.nil?
      raise "Find signature changed: #{written}" unless plain && (rest.nil? || ONE.include?(rest.type))
      raise "Find block changed: #{written}" unless block.nil? || (block.required && block.type == BLOCK)
      params = function.required_positionals.map do |given|
        if ONE.include?(given.type) then "id"
        elsif given.type == LIST then "ids"
        elsif given.type == TYPE.call(RAW) then "raw"
        else given.type.to_s
        end
      end
      lean.record(params: lean.words(params), rest: !rest.nil?, block: !block.nil?, returns: lean.words(results(function.return_type)))
    end

    def self.results(type)
      case type
      when RBS::Types::Union then type.types.flat_map { results(_1) }
      when RBS::Types::Optional then results(type.type) + ["nil"]
      when RBS::Types::Bases::Instance then ["record"]
      when RBS::Types::Bases::Nil then ["nil"]
      else [type == RECORDS ? "records" : type.to_s]
      end
    end
  end
end
