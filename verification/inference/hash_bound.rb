# frozen_string_literal: true
require_relative "compound_bound"
module HashBound
  module_function

  def writes(node,arg)
    ops = node.body.body[0...-1]
    nullable = false
    while Prism::IfNode === ops.first
      guard = ops.first
      return if guard.subsequent || !guard.statements&.body&.one?
      ret = guard.statements.body.first
      check = guard.predicate
      return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
      return unless CountRegion.ordinary?(check) && check.name == :nil? && !check.arguments
      value = ret.arguments.arguments.first
      if IdentityExit.same?(check.receiver,arg) && Prism::NilNode === value
        nullable = true
      elsif !(Prism::InstanceVariableReadNode === check.receiver && IdentityExit.same?(value,arg))
        return
      end
      ops = ops.drop(1)
    end
    [ops,nullable] unless ops.empty?
  end

  def requirement(op,arg,row,storage,positions)
    return unless Prism::CallOrWriteNode === op && !op.safe_navigation? && IdentityExit.same?(op.receiver,arg)
    lookup = op.value
    return unless CountRegion.ordinary?(lookup) && [:[],:key?].include?(lookup.name)
    return unless Prism::InstanceVariableReadNode === lookup.receiver && lookup.arguments&.arguments&.one?
    key = lookup.arguments.arguments.first
    return unless CountRegion.ordinary?(key) && !key.arguments && IdentityExit.same?(key.receiver,arg)
    return unless [key.name,op.read_name].all? { _1.to_s.match?(/\A[a-z_]\w*\z/) }
    decl = storage[[row[:key].first,:instance,lookup.receiver.name]]
    return unless decl.one?
    type = RBS::Parser.parse_type(decl.first)
    return unless RBS::Types::ClassInstance === type && type.name.to_s == "::Hash" && type.args.size == 2
    k,v = type.args.map(&:to_s)
    scalar = ->(t) { t.match?(/\A(?:bool|::[A-Z]\w*(?:::[A-Z]\w*)*)\??\z/) }
    return unless scalar.call(k)
    compound = ENV["COMPOUND_BOUND"] == "after"
    return unless compound ? CompoundBound.closed?(type.args.last) : scalar.call(v)
    hit = ConstructorBranches.hit(positions,row,lookup,lookup.name.to_s,"::Hash##{lookup.name}")
    return unless hit
    # The checker may expose V even when a missing key returns nil.
    rhs = lookup.name == :key? ? "bool" : CompoundBound.missing(type.args.last)
    return unless rhs
    {key:key.name.to_s,k:,attr:op.read_name.to_s,rhs:,hit:,decl:,field:lookup.receiver.name}
  end

  def solve(rows,storage,positions,state)
    claims = {}
    proof = []
    rows.group_by { _1[:key] }.each do |(owner,kind,id),defs|
      next unless defs.one? && kind == :instance && ![:initialize,:perform].include?(id)
      row = defs.first
      next unless row[:types] == ["untyped","untyped"] && row[:member]&.overloads&.one?
      next unless row[:member].overloads.first.method_type.type_params.empty?
      next if state.keys.any? { |o,_,slot| o == owner && Array(slot).first == id }
      exits = IdentityExit.exits(row[:node])
      next unless exits
      arg = row[:node].parameters.requireds.first.name
      ops,nullable = writes(row[:node],arg)
      next unless ops
      terms = ops.map { requirement(_1,arg,row,storage,positions) }
      next if terms.include?(nil)
      getters = terms.map { [_1[:key],_1[:k]] }.uniq.sort
      setters = terms.map { [_1[:attr],_1[:rhs]] }.uniq.sort
      names = (getters+setters).map(&:first)
      next unless names.uniq.size == names.size
      name = "::_Hydrate#{Digest::SHA256.hexdigest(JSON.generate([getters,setters]))[0,16]}"
      key = [owner,:hash_bound,id]
      claims[key] = [name,nullable,getters,setters]
      proof << {key:,source:row.values_at(:key,:sha,:path,:site),terms:,exits:,
        requires:"standard nil? and Hash, stable field contracts, missing value nil or declared value, no alias mutation, exact member dispatch, normal returns only"}
    end
    [claims,proof]
  end

  def render(dir,state)
    contracts = state.filter_map { |(_,kind,_),v| v if kind == :hash_bound }.uniq(&:first)
    return if contracts.empty?
    text = contracts.map do |name,_,getters,setters|
      lines = ["interface #{name}"]
      getters.each { |key,k| lines << "  def #{key}: () -> #{k}" }
      setters.each { |attr,v| lines << "  def #{attr}: () -> top" << "  def #{attr}=: (#{v}) -> top" }
      (lines << "end").join("\n")
    end.join("\n")
    RBS::Parser.parse_signature(text)
    File.open("#{dir}/hash_bounds.rbs","wx") { _1.puts(text) }
  end
end
