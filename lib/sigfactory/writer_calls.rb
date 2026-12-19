# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "parameters"
require_relative "results"

module Sigfactory
  # Pure: the checked texts, the calls the checker read, and Ruby's own
  # attribute writers in; the writes those calls make, and the variables
  # whose every store is one of those writes, out. A call of `name=`
  # stores its argument in `@name` when Ruby's writer is still the method
  # that runs. The checker reports no `@name =` for that call, so a reader
  # of the variable otherwise has no type. It knows Prism and nothing of
  # Steep, files, or Rails.
  #
  # A variable is counted only when every way to store it is a plain call
  # of that writer, the checker typed the call, and the receiver is the
  # class that holds the variable. A replaced writer, a send, a method
  # object, an operator write, and a writer no checked call reaches leave
  # the variable uncounted.
  module WriterCalls
    # Writes through a call that are not a plain `name = value`.
    COMPOUND = [Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # Evals that can define a method the texts do not show as a def.
    EVALS = (ClosedWorld::BODIES + ClosedWorld::STRING_EVALS).uniq.freeze #: Array[Symbol]

    # A send, a computed definition, or an eval that can name any writer.
    OPEN = "*" #: String

    # One call of a writer, as the text places it.
    Place = Data.define(
      :path, #: String
      :line, #: Integer
      :name, #: String
      :within, #: String?
      :owner #: String?
    )

    # What the texts say of the writers.
    Seen = Data.define(
      :places, #: Hash[[String, Integer, String], Place]
      :closed, #: Set[String]
      :opened_owners #: Set[String]
    )

    # @rbs texts: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs writers: Array[[String, String]]
    #: (Hash[String, String], Array[Parameters::Call], Array[[String, String]]) -> [Array[Results::Assignment], Array[[String, String]]]
    def self.decide(texts, calls, writers)
      return [[], []] if writers.empty?

      seen = scan(texts)
      assignments = [] #: Array[Results::Assignment]
      counted = [] #: Array[[String, String]]
      writers.group_by { |_owner, variable| "#{variable.delete_prefix("@")}=" }.each do |method, rows|
        owners = rows.map(&:first).uniq
        next if seen.closed.include?(method) || seen.closed.include?(OPEN)
        next if owners.any? { seen.opened_owners.include?(_1) }

        found = calls.select { _1.name == method }
        next if found.empty?
        next unless found.all? { plain?(_1, owners, seen) }

        rows.each do |owner, variable|
          mine = found.select { receiver_owners(_1, seen) == [owner] }
          next if mine.empty?

          mine.each do |call|
            place = seen.places.fetch([call.path, call.line, call.name])
            node, written = call.arguments.fetch(0)
            stored_owner = owner #: String
            stored_name = variable #: String
            stored_type = written #: String
            assignments << Results::Assignment.new(
              path: call.path, line: call.line, owner: stored_owner, name: stored_name, type: stored_type,
              input: nil, within: place.within, singleton: false, built: node == "hash"
            )
          end
          counted << [owner, variable]
        end
      end
      [assignments, counted]
    end

    # @rbs call: Parameters::Call
    # @rbs owners: Array[String]
    # @rbs seen: Seen
    #: (Parameters::Call, Array[String], Seen) -> bool
    def self.plain?(call, owners, seen)
      return false unless call.kind == "typed" && call.spread.nil? && call.keywords.empty? && call.arguments.size == 1
      return false unless seen.places.key?([call.path, call.line, call.name])

      held = receiver_owners(call, seen)
      held.size == 1 && owners.include?(held.fetch(0))
    end

    # The one class a call writes. nil is dropped: a call on nil stores
    # nothing. self with no type is the class the call is written in.
    # @rbs call: Parameters::Call
    # @rbs seen: Seen
    #: (Parameters::Call, Seen) -> Array[String]
    def self.receiver_owners(call, seen)
      type = call.receiver_type.to_s
      place = seen.places[[call.path, call.line, call.name]]
      # The checker prints self for a call on the instance the def runs
      # on. That instance is of the class the call is written in.
      if type.empty? || type == "self" || type == "instance"
        held = place&.owner
        return held ? [held] : []
      end

      arms = Results.arms(type).reject { _1 == "nil" }
      return [] unless arms.size == 1

      arm = arms.fetch(0)
      held = place&.owner
      return [held] if (arm == "self" || arm == "instance") && held

      klass = class_arm(arm)
      klass ? [klass] : []
    end

    # @rbs arm: String
    #: (String) -> String?
    def self.class_arm(arm)
      return unless arm.start_with?("::") && arm.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)

      arm
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Seen
    def self.scan(texts)
      places = {} #: Hash[[String, Integer, String], Place]
      closed = Set.new #: Set[String]
      opened_owners = Set.new #: Set[String]
      bodies = eval_bodies(texts)
      texts.each do |path, text|
        walk(Prism.parse(text).value, path, nil, nil, false, places, closed, opened_owners, bodies)
      end
      Seen.new(places: places, closed: closed, opened_owners: opened_owners)
    end

    # Methods whose body can define another method.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.eval_bodies(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        each_def(Prism.parse(text).value) do |name, body|
          found << name if body && contains_eval?(body)
        end
      end
      found
    end

    # @rbs node: Prism::Node?
    # @rbs found: ^(String, Prism::Node?) -> void
    #: (Prism::Node?) { (String, Prism::Node?) -> void } -> void
    def self.each_def(node, &found)
      return unless node

      if node.is_a?(Prism::DefNode)
        found.call(node.name.to_s, node.body)
        return
      end
      node.compact_child_nodes.each { each_def(_1, &found) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.contains_eval?(node)
      return true if node.is_a?(Prism::CallNode) && EVALS.include?(node.name)

      node.compact_child_nodes.any? { contains_eval?(_1) }
    end

    # @rbs node: Prism::Node?
    # @rbs path: String
    # @rbs owner: String?
    # @rbs within: String?
    # @rbs class_body: bool
    # @rbs places: Hash[[String, Integer, String], Place]
    # @rbs closed: Set[String]
    # @rbs opened_owners: Set[String]
    # @rbs bodies: Set[String]
    #: (Prism::Node?, String, String?, String?, bool, Hash[[String, Integer, String], Place], Set[String], Set[String], Set[String]) -> void
    def self.walk(node, path, owner, within, class_body, places, closed, opened_owners, bodies)
      return unless node

      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = absolute(node.constant_path.slice, owner)
        walk(node.body, path, name, nil, true, places, closed, opened_owners, bodies)
        return
      when Prism::SingletonClassNode
        walk(node.body, path, owner, within, true, places, closed, opened_owners, bodies)
        return
      when Prism::DefNode
        closed << node.name.to_s if writer_name?(node.name.to_s)
        walk(node.body, path, owner, node.name.to_s, false, places, closed, opened_owners, bodies)
        return
      when Prism::AliasMethodNode
        closed << node.new_name.unescaped if node.new_name.is_a?(Prism::SymbolNode) && writer_name?(node.new_name.unescaped)
      when Prism::CallNode
        note_call(node, path, owner, within, class_body, places, closed, opened_owners, bodies)
      when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode
        closed << node.write_name.to_s if writer_name?(node.write_name.to_s)
      end
      node.compact_child_nodes.each { walk(_1, path, owner, within, class_body, places, closed, opened_owners, bodies) }
    end

    # @rbs name: String
    #: (String) -> bool
    def self.writer_name?(name)
      name.end_with?("=") && !%w[== === != []=].include?(name)
    end

    # @rbs node: Prism::CallNode
    # @rbs path: String
    # @rbs owner: String?
    # @rbs within: String?
    # @rbs class_body: bool
    # @rbs places: Hash[[String, Integer, String], Place]
    # @rbs closed: Set[String]
    # @rbs opened_owners: Set[String]
    # @rbs bodies: Set[String]
    #: (Prism::CallNode, String, String?, String?, bool, Hash[[String, Integer, String], Place], Set[String], Set[String], Set[String]) -> void
    def self.note_call(node, path, owner, within, class_body, places, closed, opened_owners, bodies)
      name = node.name.to_s
      if writer_name?(name)
        places[[path, node.location.start_line, name]] = Place.new(path: path, line: node.location.start_line, name: name, within: within, owner: owner)
      end
      if %i[define_method define_singleton_method alias_method].include?(node.name)
        named = literal_name(node.arguments&.arguments&.first)
        if named
          closed << named if writer_name?(named)
        else
          closed << OPEN
        end
      end
      if ClosedWorld::SENDS.include?(node.name) || ClosedWorld::METHOD_OBJECTS.include?(node.name)
        named = literal_name(node.arguments&.arguments&.first)
        if named && writer_name?(named)
          closed << named
        elsif named.nil? && passes_value?(node)
          closed << OPEN
        end
      end
      opens = EVALS.include?(node.name) || (class_body && bodies.include?(name))
      opened_owners << owner if opens && owner && eval_on_owner?(node, owner)
      closed << OPEN if opens && owner.nil?
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal_name(node)
      node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    end

    # A send stores through a writer only when it passes the value. One
    # argument calls a reader, and a writer called with no value stores
    # nothing.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.passes_value?(node)
      args = node.arguments&.arguments || []
      return true if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      ClosedWorld::METHOD_OBJECTS.include?(node.name) ? !args.empty? : args.size >= 2
    end

    # @rbs node: Prism::CallNode
    # @rbs owner: String
    #: (Prism::CallNode, String) -> bool
    def self.eval_on_owner?(node, owner)
      return true if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      return false unless node.receiver.is_a?(Prism::ConstantReadNode) || node.receiver.is_a?(Prism::ConstantPathNode)

      written = node.receiver.slice.delete_prefix("::")
      owner.delete_prefix("::") == written || owner.end_with?("::#{written}")
    end

    # @rbs name: String
    # @rbs owner: String?
    #: (String, String?) -> String
    def self.absolute(name, owner)
      short = name.delete_prefix("::")
      return "::#{short}" if name.start_with?("::") || owner.nil?

      "#{owner}::#{short}"
    end
  end
end
