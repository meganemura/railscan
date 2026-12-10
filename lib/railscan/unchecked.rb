# frozen_string_literal: true
# rbs_inline: enabled

require_relative "diagnosis"
require_relative "workspace"

module Railscan
  # A call to a query method that only Active Record answers, with at least
  # one argument, as Steep typed it. receiver is Steep's type of the
  # receiver, with self resolved, such as singleton(::Order) or untyped;
  # text is the receiver as written, on one line, or self when the call
  # names none; origin says where an untyped receiver's type was lost, and
  # is nil when the receiver is typed.
  Query = Data.define(
    :path, #: String
    :line, #: Integer
    :column, #: Integer
    :method, #: String
    :receiver, #: String
    :text, #: String
    :origin #: Origin?
  )

  # Where an untyped receiver's type is lost: the receiver itself, or the
  # receiver its chain of calls starts from. kind is what the syntax says
  # it is: instance_variable, parameter, local_variable, call, constant,
  # self, or expression. owner is the type of self for an instance
  # variable, the method for a parameter, and the method Steep called for
  # a call, as Steep spells them; nil when Steep does not say. declared is
  # the signature files that declare the instance variable or the
  # parameter's method, empty when none does; nil when Steep does not say.
  Origin = Data.define(
    :kind, #: String
    :name, #: String
    :owner, #: String?
    :declared #: Array[String]?
  )

  # The query calls railscan could not check, and why, as far as that can
  # be said for sure. A call is checked when Steep types its receiver as a
  # model, its relation, or its association proxy, and not checked when
  # Steep types it untyped; a receiver of any other type is not a query on
  # a model. Pure: Project's queries and the facts in, a report out.
  module Unchecked
    # What each kind of origin says, by the kind railscan gives it. A kind
    # with no sentence says only that the receiver is untyped.
    REASONS = {
      "undeclared_instance_variable" => "%{owner} declares no type for %{name}",
      "instance_variable" => "%{name} is an instance variable",
      "unsigned_parameter" => "%{name} is a parameter of %{owner}, which has no signature",
      "skeleton_parameter" => "%{name} is a parameter of %{owner}, and railscan's skeleton leaves it untyped",
      "parameter" => "%{name} is a parameter of %{owner}",
      "local_variable" => "%{name} is a local variable",
      "untyped_return" => "%{owner} returns untyped",
      "call" => "it is the result of a call to %{name}"
    }.freeze #: Hash[String, String]

    # One call railscan could not check. kind is a key of REASONS, or
    # constant, self, or expression.
    Entry = Data.define(
      :path, #: String
      :line, #: Integer
      :column, #: Integer
      :method, #: String
      :receiver, #: String
      :kind, #: String
      :name, #: String
      :owner #: String?
    )

    class Entry
      #: () -> String
      def to_s
        reason = REASONS[kind]
        line = "#{path}:#{self.line}:#{column}: #{method} is not checked: #{receiver} is untyped"
        reason ? "#{line}; #{format(reason, name: name, owner: owner)}" : line
      end

      #: () -> Hash[Symbol, untyped]
      def to_h = super.compact
    end

    # checked counts the calls railscan checks; entries are the ones it
    # could not, in the order of the queries.
    Report = Data.define(
      :checked, #: Integer
      :entries #: Array[Entry]
    )

    class Report
      #: () -> String
      def summary = "checked #{checked} of #{checked + entries.size} query calls"
    end

    # @rbs queries: Array[Query]
    # @rbs facts: Facts
    #: (Array[Query], Facts) -> Report
    def self.of(queries, facts)
      untyped, typed = queries.partition { _1.receiver == "untyped" }
      checked = typed.count { Diagnosis.receiver_of(_1.receiver, facts) }
      Report.new(checked: checked, entries: untyped.map { entry(_1) })
    end

    # @rbs query: Query
    #: (Query) -> Entry
    def self.entry(query)
      origin = query.origin || Origin.new(kind: "expression", name: query.text, owner: nil, declared: nil)
      owner = origin.owner&.gsub(/(?<![\w:])::/, "")
      Entry.new(path: query.path, line: query.line, column: query.column, method: query.method, receiver: query.text,
                kind: kind(origin), name: origin.name, owner: owner)
    end

    # What can be said for sure of an origin. An instance variable is
    # undeclared only when Steep says no type is declared for it, and a
    # parameter's method has a skeleton only when railscan's signatures
    # alone declare it.
    # @rbs origin: Origin
    #: (Origin) -> String
    def self.kind(origin)
      declared = origin.declared
      case origin.kind
      when "instance_variable"
        origin.owner && declared&.empty? ? "undeclared_instance_variable" : "instance_variable"
      when "parameter"
        if origin.owner.nil? || declared.nil? then "local_variable"
        elsif declared.empty? then "unsigned_parameter"
        elsif declared.all? { _1.start_with?("#{Workspace::SIGNATURES}/") } then "skeleton_parameter"
        else "parameter"
        end
      when "call" then origin.owner ? "untyped_return" : "call"
      else origin.kind
      end
    end
  end
end
