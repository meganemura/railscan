# frozen_string_literal: true
require "prism"
require "digest"
require "set"

module MemoElements
  module_function

  # Analyze one closed sequence of clients up to the observation.
  # A dup copies the outer vector; elements themselves are not cloned.
  def solve(source,entry)
    return unless entry[:boot] && entry[:closed] && entry[:standard] && entry[:source] == Digest::SHA256.hexdigest(source)
    return unless entry[:model].match?(/\A[A-Z]\w*\z/) && entry[:owners] == ["ActiveRecord::Core","NilClass"]
    parsed = Prism.parse(source)
    return unless parsed.success?
    statements = parsed.value.statements.body
    root = statements.first
    return unless Prism::LocalVariableWriteNode === root && endpoint?(root.value,entry,:reader)
    return unless endpoint?(statements.last,entry,:consumer)
    heap = {root.location.start_offset=>Set["::#{entry[:model]}"]}
    env = {root.name=>root.location.start_offset}
    events = []
    alternatives = []
    pending = [[statements[1...-1],heap,env,events,{}]]
    steps = 0
    until pending.empty?
      remaining,memory,names,history,conditions = pending.pop
      while (stmt = remaining.shift)
        steps += 1
        return if steps > 1024
        if Prism::IfNode === stmt || Prism::UnlessNode === stmt
          guard = stmt.predicate
          return unless Prism::InstanceVariableReadNode === guard && entry.fetch(:stable_guards,[]).include?(guard.name)
          alternative = Prism::UnlessNode === stmt ? stmt.else_clause : stmt.subsequent
          return unless !alternative || Prism::ElseNode === alternative
          yes = stmt.statements&.body || []
          no = alternative&.statements&.body || []
          yes,no = no,yes if Prism::UnlessNode === stmt
          key = guard.name
          if conditions.key?(key)
            remaining = (conditions[key] ? yes : no) + remaining
          else
            pending << [no + remaining,memory.transform_values(&:dup),names.dup,history.dup,conditions.merge(key=>false)]
            conditions = conditions.merge(key=>true)
            remaining = yes + remaining
          end
        else
          return unless transfer(stmt,entry,root.location.start_offset,memory,names,history)
        end
      end
      alternatives << {conditions:,events:history,types:memory.fetch(root.location.start_offset).to_a}
    end
    types = alternatives.flat_map { _1[:types] }.uniq
    {status: :conditional,entry:,alternatives:,elements:types,returns:types.include?("nil") ? "::Array[bool]" : "::Array[true]",
     requires:"stable memo identity, closed client calls, standard Array append/dup/map, exact model construction and generated present? contracts"}
  rescue KeyError
    nil
  end

  def transfer(stmt,entry,root_id,heap,env,events)
    if Prism::LocalVariableWriteNode === stmt
      rhs = stmt.value
      if Prism::LocalVariableReadNode === rhs
        env[stmt.name] = env.fetch(rhs.name)
      elsif endpoint?(rhs,entry,:reader)
        env[stmt.name] = root_id
      elsif call?(rhs,:dup) && !rhs.arguments && Prism::LocalVariableReadNode === rhs.receiver
        id = stmt.location.start_offset
        heap[id] = heap.fetch(env.fetch(rhs.receiver.name)).dup
        env[stmt.name] = id
      else
        return
      end
      events << [stmt.location.start_offset,:bind,stmt.name,env[stmt.name]]
    else
      return unless call?(stmt,:<<) && Prism::LocalVariableReadNode === stmt.receiver && stmt.arguments&.arguments&.one?
      value = stmt.arguments.arguments.first
      if Prism::NilNode === value
        type = "nil"
      elsif call?(value,:new) && !value.arguments && Prism::ConstantReadNode === value.receiver && value.receiver.slice == entry[:model]
        type = "::#{entry[:model]}"
      else
        return
      end
      target = env.fetch(stmt.receiver.name)
      heap.fetch(target) << type
      events << [stmt.location.start_offset,:append,target,type]
    end
    true
  end

  def call?(n,name)
    Prism::CallNode === n && n.name == name && !n.safe_navigation? && !n.block
  end

  def endpoint?(n,entry,key)
    call?(n,entry.fetch(key)) && !n.arguments && call?(n.receiver,entry.fetch(:holder)) && !n.receiver.arguments && !n.receiver.receiver
  end
end
