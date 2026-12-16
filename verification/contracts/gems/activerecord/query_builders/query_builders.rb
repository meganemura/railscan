# frozen_string_literal: true

# The relation returned by a query does not depend on the columns or
# associations in the model. The gem builds those arguments separately.
require_relative "../../../contract"

module Contracts
  class QueryBuilders < Contract
    about "Filtering, ordering, joining and loading associations keep the relation of the same model."
    after "record_finders"
    NAMES = %w[order reorder joins left_outer_joins includes preload eager_load].freeze
    stands_on "activerecord",
      "lib/active_record/relation/query_methods.rb" => [
        "ActiveRecord::QueryMethods#where: WhereChain.new(spawn)",
        [["ActiveRecord::QueryMethods#where!: self"],
         ["ActiveRecord::QueryMethods#where!: def where!(opts, *rest) = _where!(opts, rest) # :nodoc:", "ActiveRecord::QueryMethods#_where!: self"]],
        "ActiveRecord::QueryMethods::WhereChain#initialize: @scope = scope",
        "ActiveRecord::QueryMethods::WhereChain#not: @scope",
        "ActiveRecord::QueryMethods::WhereChain#associated: @scope",
        "ActiveRecord::QueryMethods::WhereChain#missing: @scope",
        "ActiveRecord::QueryMethods#order: def order(*args)",
        [["ActiveRecord::QueryMethods#order!: self"],
         ["ActiveRecord::QueryMethods#order!: def order!(*args) = _order!(preprocess_order_args(args)) # :nodoc:", "ActiveRecord::QueryMethods#_order!: self"]],
        "ActiveRecord::QueryMethods#reorder: def reorder(*args)",
        [["ActiveRecord::QueryMethods#reorder!: self"],
         ["ActiveRecord::QueryMethods#reorder!: def reorder!(*args) = _reorder!(preprocess_order_args(args)) # :nodoc:", "ActiveRecord::QueryMethods#_reorder!: self"]],
        "ActiveRecord::QueryMethods#joins: def joins(*args)",
        [["ActiveRecord::QueryMethods#joins!: self"],
         ["ActiveRecord::QueryMethods#joins!: def joins!(*args) = _joins!(args) # :nodoc:", "ActiveRecord::QueryMethods#_joins!: self"]],
        "ActiveRecord::QueryMethods#left_outer_joins: def left_outer_joins(*args)",
        [["ActiveRecord::QueryMethods#left_outer_joins!: self"],
         ["ActiveRecord::QueryMethods#left_outer_joins!: def left_outer_joins!(*args) = _left_outer_joins!(args) # :nodoc:", "ActiveRecord::QueryMethods#_left_outer_joins!: self"]],
        "ActiveRecord::QueryMethods#includes: def includes(*args)",
        [["ActiveRecord::QueryMethods#includes!: self"],
         ["ActiveRecord::QueryMethods#includes!: def includes!(*args) = _includes!(args) # :nodoc:", "ActiveRecord::QueryMethods#_includes!: self"]],
        "ActiveRecord::QueryMethods#preload: def preload(*args)",
        [["ActiveRecord::QueryMethods#preload!: self"],
         ["ActiveRecord::QueryMethods#preload!: def preload!(*args) = _preload!(args) # :nodoc:", "ActiveRecord::QueryMethods#_preload!: self"]],
        "ActiveRecord::QueryMethods#eager_load: def eager_load(*args)",
        [["ActiveRecord::QueryMethods#eager_load!: self"],
         ["ActiveRecord::QueryMethods#eager_load!: def eager_load!(*args) = _eager_load!(args) # :nodoc:", "ActiveRecord::QueryMethods#_eager_load!: self"]]
      ],
      "lib/active_record/relation/spawn_methods.rb" => ["already_in_scope?(model.scope_registry) ? model.all : clone"],
      "lib/active_record/scoping/named.rb" => ["ActiveRecord::Scoping::Named::ClassMethods#all: default_scoped(all_queries: all_queries)"],
      "lib/active_record/associations/collection_proxy.rb" => ["ActiveRecord::Associations::CollectionProxy#scope: @scope ||= @association.scope"],
      "lib/active_record/associations/collection_association.rb" => ["ActiveRecord::Associations::CollectionAssociation#scope: scope.none! if null_scope?"],
      "lib/active_record/associations/association.rb" => [["ActiveRecord::Associations::Association#scope: target_scope.merge!(association_scope)", "ActiveRecord::Associations::Association#scope: target_scope.merge!(association_scope(routes))"]],
      "lib/active_record/querying.rb" => []
    stands_on "activesupport",
      "lib/active_support/core_ext/module/delegation.rb" => ["def delegate(*methods, to: nil, prefix: nil, allow_nil: nil, private: nil)"],
      "lib/active_support/delegation.rb" => ["ActiveSupport::Delegation::<<self#generate: owner.module_eval(method_def.join(\";\"), file, line)"]
    at_run_time "the scope of the query", free: "a clone and the current scope are relations of the same model"
    observed_by "query_builders_conformance"
    assumes "The app keeps the model and its association scopes on the same model"
    TYPE = "(?) -> ::%{model}::ActiveRecord_Relation"
    SHAPE = "(*untyped, **untyped)"
    DELEGATE = ["Module#delegate", "ActiveSupport::Delegation::<<self#generate"].freeze
    SCOPE = %w[CollectionProxy CollectionAssociation Association].map { "ActiveRecord::Associations::#{_1}#scope" }.freeze
    CHAIN = "ActiveRecord::QueryMethods::WhereChain"
    WHERE = "() -> (::Object & ::%{model}::_WhereChain) | (untyped, *untyped) -> ::%{model}::ActiveRecord_Relation"
    %w[not associated missing].each do |name|
      gives "%{model}::_WhereChain##{name}", TYPE, by: ["#{CHAIN}#initialize", "#{CHAIN}##{name}"],
        expands: "models", registry: name, answered_by: CHAIN
    end
    (NAMES + ["where"]).each do |name|
      type = name == "where" ? WHERE : TYPE
      query = "ActiveRecord::QueryMethods##{name}"
      by = [query, "#{query}!", "ActiveRecord::QueryMethods#_#{name}!", "ActiveRecord::SpawnMethods#spawn", "ActiveRecord::Scoping::Named::ClassMethods#all"]
      by << "#{CHAIN}#initialize" if name == "where"
      gives "%{model}::ActiveRecord_Relation##{name}", type, by:, expands: "models", registry: name, answered_by: "ActiveRecord::QueryMethods"
      gives "%{model}::<<self##{name}", type, defined_by: "delegate(*QUERYING_METHODS, to: :all)", shape: SHAPE,
        by: [*DELEGATE, *by], expands: "models", registry: name, answered_by: "ActiveRecord::Querying"
      gives "%{model}::ActiveRecord_Associations_CollectionProxy##{name}", type, defined_by: "delegate(*delegate_methods, to: :scope)", shape: SHAPE,
        by: [*DELEGATE, *SCOPE, *by], expands: "models", registry: name, answered_by: "ActiveRecord::Associations::CollectionProxy"
    end

    def self.write(page)
      page.observed
      nil
    end
  end
end
