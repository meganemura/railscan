# frozen_string_literal: true
# Conditional result at one call only. Never narrow the shared field or formal.
require "prism"
require "digest"
require "json"
require_relative "identity_exit"

module IdentityEdge
  def self.project(source, rows, calls)
    parse = Prism.parse(source)
    return {} unless parse.success?
    roots = parse.value.statements.body
    return {} unless roots.one? && Prism::ClassNode === roots.first
    klass = roots.first
    return {} unless Prism::ConstantReadNode === klass.constant_path && Prism::StatementsNode === klass.body
    owner = "::#{klass.constant_path.name}"
    definitions = klass.body.body.filter_map do |node|
      if Prism::CallNode === node && !node.receiver && node.name == :private && !node.block && node.arguments&.arguments&.one?
        node = node.arguments.arguments.first
      end
      node if Prism::DefNode === node && !node.receiver
    end.group_by(&:name)
    rows.filter_map do |row|
      next if row.singleton || row.built || row.owner != owner || !row.returns.empty?
      candidates = definitions[row.name.to_sym]
      next unless candidates&.one? && candidates.first.location.start_line == row.line
      body = candidates.first.body
      next unless Prism::StatementsNode === body && body.body.one?
      send = body.body.first
      next unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments&.arguments&.one?
      targets = definitions[send.name]
      next unless targets&.one?
      target = targets.first
      params = target.parameters
      next unless params && params.compact_child_nodes.one? && Prism::RequiredParameterNode === params.requireds.first
      next unless Prism::StatementsNode === target.body && target.body.body.one?
      expr = target.body.body.first
      value = Prism::InstanceVariableWriteNode === expr ? expr.value : expr
      next unless IdentityExit.same?(value,params.requireds.first.name)
      edges = calls.select { _1.line == send.location.start_line && _1.name == send.name.to_s }
      next unless edges.one?
      edge = edges.first
      next unless edge.kind == "typed" && !edge.receiver && edge.reached == ["#{owner}##{send.name}"]
      next unless edge.arguments.one? && edge.keywords.empty? && !edge.spread
      type = edge.arguments.first.last
      next unless type.match?(/\A(?:::[A-Z]\w*)+\z/) && type != row.body
      next unless row.body == "untyped" || row.body.delete("()").split(" | ").include?(type)
      [row,{path:row.path,line:edge.line,source:Digest::SHA256.hexdigest(source),target:edge.reached.first,
        definition:target.location.start_line,previous:row.body,result:type,
        assumes:"Boot dispatch complete, exact source definition unchanged, argument typed on every normal path"}]
    end.to_h
  end

  def results(paths = [])
    rows = super
    return rows unless Thread.current[:gateway_boot]
    edges = calls(paths).group_by(&:path)
    changes = {}
    rows.group_by(&:path).each do |path, group|
      next unless path.end_with?(".rb") && edges.key?(path) && group.any? { _1.body == "untyped" || _1.body.include?(" | ") }
      changes.merge!(IdentityEdge.project(File.binread(File.join(@root,path)),group,edges.fetch(path)))
    end
    rows.map do |row|
      proof = changes[row] or next row
      coverage = Thread.current[:gateway_table].coverage.check(row.owner,proof.fetch(:target).split("#").last.to_sym,row.owner)
      next row unless coverage && coverage[:observed]
      proof = proof.merge(coverage:)
      File.open(Thread.current[:gateway_log],"a") { _1.puts JSON.generate(proof.merge(boot:Thread.current[:gateway_boot])) }
      row.with(body:proof.fetch(:result))
    end
  end
end
