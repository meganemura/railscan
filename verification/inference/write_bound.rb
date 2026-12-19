# frozen_string_literal: true
module WriteBound
  module_function

  # Sufficient structural precondition for a normal return, never a claim
  # that a particular caller or a closed population is the entire domain.
  def solve(rows,state)
    claims = {}
    proof = []
    rows.group_by { _1[:key] }.each do |(owner,kind,id),defs|
      next unless kind == :instance && defs.one? && ![:initialize,:perform].include?(id)
      row = defs.first
      next unless row[:types] == ["untyped","untyped"] && row[:member]&.overloads&.one?
      mt = row[:member].overloads.first.method_type
      next unless mt.type_params.empty? && mt.type.required_positionals.one?
      next if state.keys.any? { |o,_,slot| o == owner && Array(slot).first == id }
      exits = IdentityExit.exits(row[:node])
      next unless exits
      arg = row[:node].parameters.requireds.first.name
      body = row[:node].body.body[0...-1]
      nullable = false
      if Prism::IfNode === body.first && CountRegion.ordinary?(body.first.predicate) && IdentityExit.same?(body.first.predicate.receiver,arg) &&
          body.first.predicate.name == :nil? && !body.first.subsequent && body.first.statements.body.one? &&
          Prism::ReturnNode === body.first.statements.body.first &&
          Prism::NilNode === body.first.statements.body.first.arguments.arguments.first
        nullable = true
        body = body.drop(1)
      end
      if Prism::IfNode === body.first && Prism::InstanceVariableReadNode === body.first.predicate &&
          !body.first.subsequent && body.first.statements&.body&.one? && Prism::ReturnNode === body.first.statements.body.first
        body = body.drop(1)
      end
      next if body.empty?
      attrs = body.map do |op|
        next unless Prism::CallOrWriteNode === op && !op.safe_navigation? && IdentityExit.same?(op.receiver,arg)
        next unless op.read_name.to_s.match?(/\A[a-z_]\w*\z/) && op.write_name.to_s == "#{op.read_name}="
        next unless Prism::StringNode === op.value
        op.read_name.to_s
      end
      next if attrs.include?(nil)
      attrs = attrs.uniq.sort
      interface = "::_Writable#{Digest::SHA256.hexdigest(JSON.generate([nullable,attrs]))[0,16]}"
      key = [owner,:write_bound,id]
      claims[key] = [interface,nullable,attrs]
      proof << {key:,source:row.values_at(:key,:sha,:path,:site),exits:,attrs:,nullable:,
        requires:"standard nil?; each reader accepts no arguments and setter accepts String; no binding mutation; read and writer results discarded; normal exits only"}
    end
    [claims,proof]
  end

  def signature(bound)
    contract,nullable = bound
    if nullable && ENV["WRITE_BOUND"] == "intersection"
      ["(Input & #{contract})?", "::Object"]
    else
      [nullable ? "Input?" : "Input",contract]
    end
  end

  def render(dir,state)

    contracts = state.filter_map { |(_,kind,_),v| v if kind == :write_bound }.uniq
    return if contracts.empty?
    text = contracts.map do |name,nullable,attrs|
      lines = ["interface #{name}"]
      lines << "  def nil?: () -> bool" if nullable && ENV["WRITE_BOUND"] != "intersection"
      attrs.each do |attr|
        lines << "  def #{attr}: () -> top" << "  def #{attr}=: (::String) -> top"
      end
      (lines << "end").join("\n")
    end.join("\n")
    RBS::Parser.parse_signature(text)
    File.open("#{dir}/write_bounds.rbs","wx") { _1.puts(text) }
  end
end
