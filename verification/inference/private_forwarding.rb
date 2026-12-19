# frozen_string_literal: true

require "prism"

# Discovery only. Capture direct forwards and list missing evidence;
# this index alone never discharges dispatch, reachability, or exposure.
class PrivateForwarding
  Edge = Data.define(:caller, :callee, :line, :source, :reason, :location, :foreign)

  def self.index(source, private_names)
    program = Prism.parse(source)
    raise ArgumentError unless program.success?
    results = []
    queue = [program.value]
    queue.each do |node|
      if node.is_a?(Prism::DefNode)
        new(node, private_names, results).scan
      else
        queue.concat(node.compact_child_nodes)
      end
    end
    results
  end

  def initialize(definition, targets, results)
    @definition = definition
    @targets = targets
    @results = results
  end

  def scan
    return unless @definition.body
    params = @definition.parameters&.requireds || []
    @formal = params.first&.name if params.first.is_a?(Prism::RequiredParameterNode)
    @rebound = false
    @dynamic = false
    @sites = []
    visit(@definition.body, [])
    @sites.each do |node, shadow|
      input = node.arguments&.arguments&.first
      reason = if node.receiver || node.block || node.arguments&.arguments&.size != 1
                 :unsupported_call
               elsif !@formal || !input.is_a?(Prism::LocalVariableReadNode) || input.name != @formal
                 :origin
               elsif shadow
                 :shadowed
               elsif @rebound || @dynamic
                 :mutable_frame
               end
      @results << Edge.new(@definition.name, node.name, node.location.start_line, input&.slice, reason,
        node.location, !!node.receiver && !(Prism::SelfNode === node.receiver))
    end
  end

  def visit(node, locals)
    return if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
    case node
    when Prism::BlockNode, Prism::LambdaNode
      locals = locals + node.locals
    when Prism::CallNode
      @sites << [node, locals.include?(@formal)] if @targets.include?(node.name)
      @dynamic = true if %i[binding eval local_variable_set send public_send __send__].include?(node.name)
    else
      if node.type.to_s.start_with?("local_variable_") && !node.is_a?(Prism::LocalVariableReadNode)
        @rebound = true if node.respond_to?(:name) && node.name == @formal
      end
    end
    node.compact_child_nodes.each { visit(_1, locals) }
  end
end

if $PROGRAM_NAME == __FILE__
  source = <<~SRC
    class Collector
      def run
        items.each { |item| consume(item) }
      end
      private def consume(item)
        checks.each { |check| stop?(item) }
        consume(item) unless stop?(item)
      end
      private def changed(item)
        item = other if skip?
        consume(item)
      end
      private def shadow(item)
        other.each { |item| consume(item) }
      end
      private def indirect(item)
        save(binding)
        consume(item)
      end
    end
  SRC
  rows = PrivateForwarding.index(source, %i[consume stop?])
  raise rows.inspect unless rows.map(&:reason) == [:origin, nil, nil, nil, :mutable_frame, :shadowed, :mutable_frame]
  puts rows.map(&:reason).tally
end
