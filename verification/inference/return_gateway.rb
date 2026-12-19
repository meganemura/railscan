# frozen_string_literal: true
# Recheck exactly one explicit return. An unknown tail or another
# untracked exit must still be rejected by the ordinary result join.
module ReturnGateway
  def return_leaf(body)
    return unless body && simple_gateway?(body)
    nodes = [body]
    nodes.each { nodes.concat(_1.children.grep(Parser::AST::Node)) }
    exits = nodes.select { _1.type == :return }
    return unless exits.one? && exits.first.children.one?
    value = exits.first.children.first
    value if value.type == :send && value.children.last&.respond_to?(:type) && value.children.last.type == :kwargs
  end

  def record_return(body,proof)
    row = proof.merge(exit:"explicit",method_source:Digest::SHA256.hexdigest(body.loc.expression.source),
                      boot:Thread.current[:gateway_boot])
    File.open(Thread.current[:gateway_log],"a") { _1.puts JSON.generate(row) }
  end

  module SteepArm
    include ReturnGateway
    # Steep sometimes already knows a tail that Scarp must recover.
    # Record an independent witness without changing the known result.
    def body_type(node,typing,parents)
      raw = super
      return raw unless Thread.current[:gateway_table] && raw != "untyped" && node&.type == :begin
      return raw unless node.children.any? { _1.type == :if && _1.children.compact.any? { |part| part.type == :return } }
      proof = gateway_proof(node,typing)
      if proof && proof.fetch(:declarations).last.last == raw
        File.open(Thread.current[:gateway_log],"a") { _1.puts JSON.generate(proof.merge(boot:Thread.current[:gateway_boot])) }
      end
      raw
    end

    def return_types_of(node,typing,parents)
      values = super
      return values if ENV["RETURN_EDGE"] == "observe"
      return values unless Thread.current[:gateway_table] && values == ["untyped"]
      leaf = return_leaf(node) or return values
      proof = steep_join(leaf,node,typing) or return values
      record_return(node,proof)
      [proof.fetch(:result)]
    end
  end

  module ScarpArm
    include ReturnGateway
    def results(paths = [])
      rows = super
      return rows if ENV["RETURN_EDGE"] == "observe"
      table = Thread.current[:gateway_table] or return rows
      files = files_with_results
      rows.map do |row|
        next row unless row.returns == ["untyped"] && !row.singleton && !row.built && files.key?(row.path)
        file = files.fetch(row.path)
        entries = file.fetch("results",[]).select { _1["method_name"] == row.name && _1.dig("start","line") == row.line && _1["class_name"] == row.owner }
        next row unless entries.one? && entries.first["returns"]&.one?
        value = entries.first["returns"].first
        next row unless value["chosen_by_untyped"] && !value["untyped_branch"]
        root,parents = tree(row.path)
        defs = [root,*parents.keys].compact.select { _1.type == :def && _1.location.line == row.line && _1.children.first.to_s == row.name }
        next row unless defs.one?
        body = defs.first.children.last
        leaf = return_leaf(body) or next row
        next row unless leaf.children.first.nil?
        next row if respond_to?(:receiver_paths,true) && receiver_paths(file,parents).lost_return?(body)
        calls = file.fetch("calls",[]).reject { _1["built"] }.group_by { [range_in(_1),_1["method_name"]] }
        proof = scarp_proof(leaf,calls,table,row.owner)
        next row unless proof && proof[:result] == value["type"]
        record_return(body,proof)
        row.with(returns:[proof.fetch(:result)])
      end
    end
  end
end
