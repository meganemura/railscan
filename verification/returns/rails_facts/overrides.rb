# frozen_string_literal: true

module RailsFacts
  # An overridden getter and its storage are separate derivations.
  class Overrides
    def initialize(job)
      @job = job
    end

    def read(expr)
      return unless Prism::CallNode === expr
      return unless (expr.name == :[] && Prism::SelfNode === expr.receiver) ||
        (expr.name == :read_attribute && !expr.receiver)
      args = expr.arguments&.arguments
      @job.db.literal(args.first) if args&.one?
    end

    def type_for(row, proposed)
      owner, name = row.values_at(:owner,:name)
      meta = @job.db.models.fetch(owner)
      definitions = meta[:body].grep(Prism::DefNode).select { !_1.receiver && _1.name.to_s == name }
      return unless definitions.one?
      definition = definitions.first
      return if definition.parameters || !(Prism::StatementsNode === definition.body)
      observed = row[:observed]
      return unless observed && observed["owner"] == owner && observed["sha"] == meta[:site][:sha] &&
        observed["line"] == definition.location.start_line && observed["original"] == name
      body = definition.body.body
      tail = body.last
      if body.one? && Prism::CallNode === tail && Prism::ForwardingSuperNode === tail.receiver &&
         observed["super_kind"] == row[:kind].to_s && !tail.arguments
        return [proposed,:html_safe] if tail.name == :html_safe && proposed == "::String?" && !tail.block
        if tail.name == :tap && Prism::BlockNode === tail.block
          nodes = [tail.block]
          nodes.each { nodes.concat(_1.compact_child_nodes) }
          return if nodes.any? { Prism::ReturnNode === _1 || Prism::BreakNode === _1 }
          return [proposed,:tap]
        end
      end
      return unless row[:kind] == :column
      if read(tail) == name
        nodes = [definition]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        return [proposed,:raw_column] unless nodes.any? { Prism::ReturnNode === _1 }
      end
      if body.one? && Prism::CallNode === tail && !tail.arguments && !tail.block &&
         Prism::CallNode === tail.receiver && !tail.receiver.receiver && !tail.receiver.arguments
        target = @job.edges[[owner,tail.receiver.name.to_s]]
        if target && target.last.nil?
          result = @job.signatures[[target.first,tail.name.to_s]]
          return [result,:association_read] if result
        end
      end
      return unless proposed == "::String?" && body.size == 3 && body.first.slice.match?(/\Areturn nil if \w+\.blank\?\z/)
      assign = body[1]
      return unless Prism::MultiWriteNode === assign && assign.lefts.size == 3 && Prism::LocalVariableReadNode === tail
      return unless assign.lefts.all? { Prism::LocalVariableTargetNode === _1 } && assign.lefts.last.name == tail.name
      call = assign.value
      return unless Prism::CallNode === call && call.name == :partition && Prism::CallNode === call.receiver &&
        !call.receiver.receiver && !call.receiver.arguments && !call.block
      raw = meta[:body].grep(Prism::DefNode).select { !_1.receiver && _1.name == call.receiver.name }
      return unless raw.one? && Prism::StatementsNode === raw.first.body && raw.first.body.body.one? &&
        read(raw.first.body.body.first) == name
      return unless @job.boot.dig(owner,"methods",call.receiver.name.to_s,"line") == raw.first.location.start_line
      [proposed,:string_partition]
    end

    def run
      @job.rows.each do |row|
        next unless row[:reason] == :override && row[:candidate]
        type, rule = type_for(row,row[:candidate])
        next unless type
        row.merge!(type:, reason: nil, rule:, verified: false)
        @job.signatures[[row[:owner],row[:name]]] = type
      end
    end
  end
end
