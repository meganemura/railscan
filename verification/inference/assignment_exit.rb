# frozen_string_literal: true
module AssignmentExit
  module_function

  def tail(row)
    body = row[:node].body
    return unless Prism::StatementsNode === body
    return if body.breadth_first_search { |n| %i[return_node break_node next_node block_node begin_node lambda_node def_node].include?(n.type) }
    stmt = body.body.last
    guarded = Prism::IfNode === stmt
    return if guarded && stmt.subsequent
    write = guarded ? stmt.statements&.body&.last : stmt
    [write,guarded] if Prism::InstanceVariableWriteNode === write
  end

  # An assignment returns this particular RHS, not the join of every write.
  def solve(rows,projection)
    result = {}
    evidence = []
    return [result,evidence] unless projection[:group] == :group_projection && projection[:conflicts].empty?
    storage = projection[:origins].first
    return [result,evidence] unless storage && storage[:group] == :group_storage && storage[:conflicts].empty?
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name != :initialize && row[:types]&.last == "untyped"
      last,guarded = tail(row)
      next unless last
      field = [owner,:ivar,last.name]
      sources = storage[:origins].select { _1[:field] == field }
      next unless sources.one?
      source = sources.first
      writes = source.fetch(:writers,[source])
      candidates = writes.select do |write|
        write[:writer] == row.values_at(:key,:sha,:site) &&
          (write[:offset] || source[:write].first.last) == last.location.start_offset
      end
      next unless candidates.one?
      writer = candidates.first
      next if writer[:reset]
      value = writer[:value] || storage[:claims].to_h.fetch(field).delete_prefix("(").delete_suffix(")?")
      key = [owner,:return,name]
      result[key] = guarded ? "(#{value})?" : value
      evidence << {key:,field:,writer:,offset:last.location.start_offset,guarded:,
        requires:"normal assignment returns exact RHS, absent else returns nil; revoke on exit, control or writer change"}
    end
    [result,evidence]
  end

  # No field invariant is needed for a tail write with a known RHS.
  def direct(rows,positions,state,tap)
    values = {}
    proof = []
    return [values,proof] unless tap && tap[:conflicts].empty?
    rows.each do |r|
      owner,kind,id = r[:key]
      next unless kind == :instance && id != :initialize && r[:types]&.last == "untyped"
      write,guarded = tail(r)
      next unless write
      call = write.value
      next unless CountRegion.ordinary?(call) && !call.arguments
      recv = call.receiver
      next unless CountRegion.ordinary?(recv) && recv.name == :new && !recv.arguments && Prism::ConstantReadNode === recv.receiver
      klass = "::#{recv.receiver.name}"
      ctor = ConstructorBranches.hit(positions,r,recv,"new","::BasicObject.new")
      next unless ctor && ctor.last == klass
      dispatch = ConstructorBranches.hit(positions,r,call,call.name.to_s,"#{klass}##{call.name}")
      next unless dispatch
      target = [klass,:return,call.name]
      origins = tap[:origins].select { _1[:key] == target }
      value = state[target]
      next unless origins.one? && value && value == tap[:claims].to_h[target]
      key = [owner,:return,id]
      next if state.key?(key)
      values[key] = guarded ? "(#{value})?" : value
      proof << {key:,ctor:,dispatch:,origin:origins.first,source:r.values_at(:key,:sha,:site),
        guarded:,write:write.location.start_offset,requires:"normal RHS and exact dispatch; no assertion about the field before or after the assignment"}
    end
    [values,proof]
  end
end
