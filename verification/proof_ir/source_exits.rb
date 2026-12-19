# frozen_string_literal: true

# Propose exits from Prism. The verifier reads the full def bytes separately.
require_relative "../../lib/sigfactory/bodies"
require_relative "../dependencies/inventory"

require_relative "source_encoding"

module SourceExits
  def self.origin(node)
    case node
    when Prism::SelfNode then "self"
    when Prism::TrueNode then "true"
    when Prism::FalseNode then "false"
    when Prism::NilNode then "nil"
    when Prism::LocalVariableReadNode then "arg:0" if node.depth.zero?
    when Prism::InstanceVariableReadNode then node.name.to_s
    end
  end

  def self.propose(node)
    case node
    when Prism::IfNode
      return unless node.subsequent.is_a?(Prism::ElseNode)
      return unless origin(node.predicate)
      [node.statements, node.subsequent.statements].map do |branch|
        return unless branch&.body&.one?
        origin(branch.body.first)
      end
    when Prism::AndNode, Prism::OrNode
      [origin(node.left), origin(node.right)]
    else
      [origin(node)]
    end
  end

  IDENT = /[a-z_][a-z_0-9]*/
  MULTILINE = /\Adef #{IDENT}[?!]?(?:\(#{IDENT}\)| #{IDENT})?(?: +\#[^\n]*)?\n(?: *\#[^\n]*\n)* *[a-zA-Z_0-9@?:&| ]+(?:\#[^\n]*)?\n *end\z/
  COMPACT = /\Adef [a-z_]+[?!]?(?:; *|\(\) +)(?:self|true|false|nil|@[a-z_]+)(?:; *| )end\z/

  # Ask the existing reader to propose a member for this definition.
  # Keep its assumptions. No member is installed in the app.
  def self.member(node)
    evidence = Readers.infer(node, {})
    return {} unless evidence
    fn = Readers.function(evidence.fetch(:type), evidence[:projection], evidence.fetch(:formals, []).size)
    { member: "def #{node.name}: #{fn}", assumptions: evidence.fetch(:assumptions) }
  end

  def self.rows(source, members: false)
    _, parsed = SourceEncoding.read(source)
    methods = Sigfactory::Bodies.of(source).select(&:digest).to_h { [_1.range.begin, _1] }
    rows = []
    parsed.value.breadth_first_search do |node|
      next unless node.is_a?(Prism::DefNode) && !node.receiver && node.body.is_a?(Prism::StatementsNode)
      method = methods[node.location.start_offset]
      next unless method && node.body.body.one?
      if node.parameters
        required = node.parameters.requireds
        next unless required.one? && required.first.is_a?(Prism::RequiredParameterNode)
        next unless node.parameters.compact_child_nodes == required
      end
      raw = source.byteslice(method.range)
      # Prefilter only. The Lean decoder rejects extra statements independently.
      next unless MULTILINE.match?(raw) || COMPACT.match?(raw)
      tags = propose(node.body.body.first)
      next if !tags || tags.include?(nil)
      rows << { **(members ? member(node) : {}), key: method.key, digest: method.digest, start: method.range.begin, stop: method.range.end,
                name: node.name.to_s, argument: !node.parameters.nil?,
                exits: tags.map { |value| { line: node.body.location.start_line, value: } } }
      false
    end
    rows
  end
end
