# frozen_string_literal: true
# rbs_inline: enabled

module Railscan
  # The query methods railscan writes for every model, each with the kind of
  # argument it takes. Signatures writes one code path per kind, and Diagnosis
  # reads the same kinds to say what a failed call got wrong.
  module Registry
    # kind: what the arguments name. returns: what a call returns, by name.
    # many: a columns method takes any number of columns. directions: order
    # takes column: :asc | :desc keywords. block: the method takes a block
    # that receives a record. also: overloads written as they are, with
    # %{model}, %{relation}, %{key}, and %{returns} filled in; lead overloads
    # come first, because Steep takes the first overload that fits.
    Entry = Data.define(
      :name, #: String
      :kind, #: Symbol
      :receivers, #: Array[Symbol]
      :returns, #: Symbol
      :many, #: bool
      :directions, #: bool
      :block, #: bool
      :lead, #: Array[String]
      :also #: Array[String]
    )

    QUERY = %i[class relation proxy].freeze #: Array[Symbol]
    SQL = "(::String sql, *untyped binds) -> %{returns}" #: String

    # @rbs name: String
    # @rbs kind: Symbol
    # @rbs returns: Symbol
    # @rbs receivers: Array[Symbol]
    # @rbs many: bool
    # @rbs directions: bool
    # @rbs block: bool
    # @rbs lead: Array[String]
    # @rbs also: Array[String]
    #: (String, Symbol, Symbol, ?receivers: Array[Symbol], ?many: bool, ?directions: bool, ?block: bool, ?lead: Array[String], ?also: Array[String]) -> Entry
    def self.entry(name, kind, returns, receivers: QUERY, many: false, directions: false, block: false, lead: [], also: [])
      Entry.new(name: name, kind: kind, receivers: receivers, returns: returns, many: many, directions: directions, block: block, lead: lead, also: also)
    end

    METHODS = [
      # A condition names a column, a belongs_to association by its record, or
      # an association or table for nested conditions.
      # where() starts a where.not chain, which this version leaves untyped.
      entry("where", :conditions, :relation, lead: ["() -> untyped"], also: [SQL, "(::Hash[::String, untyped] conditions) -> %{returns}"]),
      entry("rewhere", :conditions, :relation),
      entry("find_by", :conditions, :record_or_nil, also: [SQL]),
      entry("find_by!", :conditions, :record, also: [SQL]),
      entry("exists?", :conditions, :bool, also: ["() -> bool", "(%{key} | ::Array[untyped] | false conditions) -> bool"]),
      entry("find_or_create_by", :conditions, :record, block: true),
      entry("find_or_create_by!", :conditions, :record, block: true),
      entry("find_or_initialize_by", :conditions, :record, block: true),
      entry("create_with", :conditions, :relation, also: ["(nil) -> %{returns}"]),

      # Attributes name what an assignment accepts. A Hash with String keys,
      # such as permitted params, is taken as it is.
      entry("new", :attributes, :record, block: true),
      entry("build", :attributes, :record, receivers: %i[relation proxy], block: true),
      entry("create", :attributes, :record, block: true),
      entry("create!", :attributes, :record, block: true),
      entry("update", :attributes, :bool, receivers: %i[record]),
      entry("update!", :attributes, :true, receivers: %i[record]),
      entry("assign_attributes", :attributes, :void, receivers: %i[record]),

      # Columns are literal symbols of the column names.
      entry("order", :columns, :relation, many: true, directions: true),
      entry("reorder", :columns, :relation, many: true, directions: true),
      entry("select", :columns, :relation, many: true, also: ["() { (%{model}) -> boolish } -> ::Array[%{model}]"]),
      entry("group", :columns, :untyped, many: true),
      entry("pluck", :columns, :each_read, many: true),
      entry("pick", :columns, :one_read, many: true),
      entry("minimum", :columns, :one_read),
      entry("maximum", :columns, :one_read),
      entry("sum", :columns, :untyped, also: ["[T] (?T initial_value) { (%{model}) -> T } -> T"]),
      entry("average", :columns, :untyped),

      # Associations are literal symbols of the association names; a nested
      # hash is not checked.
      entry("includes", :associations, :relation),
      entry("preload", :associations, :relation),
      entry("eager_load", :associations, :relation),
      entry("joins", :associations, :relation, also: ["(::String sql) -> %{returns}"]),
      entry("left_joins", :associations, :relation, also: ["(::String sql) -> %{returns}"]),
      entry("left_outer_joins", :associations, :relation, also: ["(::String sql) -> %{returns}"]),

      # find takes what the primary key accepts.
      entry("find", :key, :record, also: ["() { (%{model}) -> boolish } -> %{model}?"])
    ].freeze #: Array[Entry]

    BY_NAME = METHODS.group_by(&:name).freeze #: Hash[String, Array[Entry]]

    # The entry for a call on a receiver, or nil when railscan does not write
    # that method there.
    # @rbs name: String
    # @rbs receiver: Symbol
    #: (String, Symbol) -> Entry?
    def self.find(name, receiver) = BY_NAME.fetch(name, []).find { _1.receivers.include?(receiver) }
  end
end
