# frozen_string_literal: true
require "prism"
require "digest"

module RelationTransfer
  module_function
  SOURCE = <<~'APP'
    class Desk
      def topic(viewer)
        stash(Topic.top(viewer))
      end
      def draft(text)
        stash(Alert.preview(text))
      end
      def chosen
        @current
      end
      def chosen_id
        @current&.id
      end
      private
      def stash(value)
        @current = value
      end
    end
  APP

  def analyze(source,targets,calls,open:false)
    ast = Prism.parse(source)
    return unless ast.success? && ast.value.statements.body.one?
    host = ast.value.statements.body.first
    return unless Prism::ClassNode === host && !host.superclass && Prism::StatementsNode === host.body
    members = host.body.body
    writer = members.last
    return unless members.size >= 2 && members[-2].slice == "private" && Prism::DefNode === writer
    defs = members.grep(Prism::DefNode)
    return unless defs.size == members.size-1 && defs.map(&:name).uniq.size == defs.size
    return unless defs.all? { !_1.receiver && Prism::StatementsNode === _1.body && _1.body.body.one? }
    ps = writer.parameters
    return unless ps && ps.requireds.one? && ps.requireds == ps.compact_child_nodes
    formal = ps.requireds.first
    write = writer.body.body.first
    return unless Prism::RequiredParameterNode === formal && Prism::InstanceVariableWriteNode === write &&
      Prism::LocalVariableReadNode === write.value && write.value.name == formal.name
    identity = {owner:host.constant_path.slice,source:Digest::SHA256.hexdigest(source),
      param:formal.name,writer:writer.name,field:write.name,at:write.location.start_offset}
    edges = {}
    defs.take(defs.size-1).each do |fn|
      return if fn.parameters && !(fn.parameters.requireds.all?(Prism::RequiredParameterNode) && fn.parameters.compact_child_nodes == fn.parameters.requireds)
      expr = fn.body.body.first
      next if Prism::InstanceVariableReadNode === expr && expr.name == write.name
      next if Prism::CallNode === expr && Prism::InstanceVariableReadNode === expr.receiver &&
        expr.receiver.name == write.name && !expr.arguments && !expr.block
      edge = origin(expr,host,writer,targets,calls)
      return unless open || edge
      edges[fn.name] = edge if edge
    end
    if open
      return identity.merge(edges:,relays:relays(defs,writer,identity[:owner],calls),assumptions:"Stable private definition, no typed storage claim, any writer input")
    end
    return if edges.empty?
    types = edges.values.flat_map { _1[:type].scan(/::\w+/) }.uniq.sort
    identity.merge(edges:,domain:"(#{(types+["nil"]).join(" | ")})",
      assumptions:"Single owner, exact private dispatch, all writes and callers, no reflective entry, ordinary readers")
  end

  # Each normal return equals the opaque input. Grow only from a proved
  # identity, so a cycle of forwarding methods cannot seed itself.
  def relays(defs,writer,owner,calls)
    known = {}
    loop do
      size = known.size
      defs.each do |fn|
        next if fn == writer || known.key?(fn.name)
        ps = fn.parameters
        next unless ps && ps.requireds.one? && ps.compact_child_nodes == ps.requireds
        param = ps.requireds.first
        next unless Prism::RequiredParameterNode === param
        expr = fn.body.body.first
        next unless Prism::CallNode === expr && expr.receiver.nil? && !expr.block && expr.arguments&.arguments&.one?
        next unless expr.name == writer.name || known.key?(expr.name)
        arg = expr.arguments.arguments.first
        next unless Prism::LocalVariableReadNode === arg && arg.name == param.name
        line = expr.location.start_line
        seen = calls.select { _1.line == line }
        next unless seen.size == 1 && seen.first.kind == "typed" && seen.first.reached == ["::#{owner}##{expr.name}"]
        known[fn.name] = {param:param.name,callee:expr.name,line:}
      end
      return known if known.size == size
    end
  end

  def origin(expr,host,writer,targets,calls)
    return unless Prism::CallNode === expr && !expr.receiver && expr.name == writer.name &&
      !expr.block && expr.arguments&.arguments&.one?
    actual = expr.arguments.arguments.first
    return unless Prism::CallNode === actual && Prism::ConstantReadNode === actual.receiver &&
      !actual.block && !actual.safe_navigation? && actual.arguments&.arguments&.all?(Prism::LocalVariableReadNode)
    name = "::#{actual.receiver.name}.#{actual.name}"
    type = targets[name]
    return unless type && type.match?(/\A\((?:::\w+ \| nil|nil \| ::\w+)\)\z/)
    line = expr.location.start_line
    expected = ["::#{host.constant_path.slice}##{writer.name}",name]
    observed = calls.select { _1.line == line }
    return unless observed.size == 2 && observed.all? { _1.kind == "typed" && _1.reached.one? }
    return unless observed.flat_map(&:reached).sort == expected.sort
    carrier = observed.find { _1.reached == [expected.first] } or return
    return unless carrier.arguments.size == 1 && carrier.arguments.first.last == type
    {name:,type:,line:,site:actual.location.start_offset}
  end
end

module RelationTransfer
  def self.emit(base,proof,kind:)
    return base unless proof
    if [:open,:relay].include?(kind)
      return base if base.include?("#{proof[:field]}:")
      projected = base.sub(/(private def #{proof[:writer]}: )\(untyped #{proof[:param]}\)( .* -> )untyped$/) do
        $1 + "[Stored] (Stored #{proof[:param]})" + $2 + "Stored"
      end
      return projected if projected == base || kind == :open
      proof.fetch(:relays).each do |name,step|
        param = Regexp.escape(step.fetch(:param).to_s)
        projected = projected.sub(/(def #{Regexp.escape(name.to_s)}: )\(untyped #{param}\)( .* -> )untyped$/) do
          $1 + "[Stored] (Stored #{step[:param]})" + $2 + "Stored"
        end
      end
      return projected
    end
    domain = proof.fetch(:domain)
    field = proof.fetch(:field)
    return base if base.include?("#{field}:")
    with_field = base.sub(/^(class .*\n)/) { |header| "#{header}  #{field}: #{domain}\n" }
    signature = if kind == :bound
                  "[Stored < #{domain}] (Stored #{proof[:param]})"
                else
                  "(#{domain} #{proof[:param]})"
                end
    result = kind == :bound ? "Stored" : domain
    edited = with_field.sub(/(private def #{proof[:writer]}: )\(untyped #{proof[:param]}\)( .* -> )untyped$/) do
      $1 + signature + $2 + result
    end
    edited == with_field ? base : edited
  end
end
