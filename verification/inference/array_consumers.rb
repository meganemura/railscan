# frozen_string_literal: true
require "rbs"

module ArrayConsumers
  module_function

  def guarded(klass,fn)
    bind,guard,*changes,tail = fn.body.body
    return unless Prism::LocalVariableWriteNode === bind && ReaderCycle.plain?(bind.value)
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
    test = guard.predicate
    [test,tail].each do |call|
      return unless Prism::CallNode === call && !call.block && !call.arguments && !call.safe_navigation?
      return unless Prism::LocalVariableReadNode === call.receiver && call.receiver.name == bind.name
    end
    return unless test.name == :empty? && [:first,:last].include?(tail.name)
    ret = guard.statements.body.first
    return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
    fallback = case ret.arguments.arguments.first
    when Prism::StringNode then "::String"
    when Prism::IntegerNode then "::Integer"
    when Prism::NilNode then "nil"
    else return
    end
    updates = changes.map do |call|
      return unless Prism::CallNode === call && !call.block && !call.safe_navigation?
      return unless Prism::LocalVariableReadNode === call.receiver && call.receiver.name == bind.name
      case call.name
      when :clear,:reverse!,:shift,:pop
        return if call.arguments
        [call.name,nil,call.location.start_offset]
      when :push,:<<
        return unless call.arguments&.arguments&.one?
        value = case call.arguments.arguments.first
        when Prism::StringNode then "::String"
        when Prism::IntegerNode then "::Integer"
        when Prism::NilNode then "nil"
        else return
        end
        [:push,value,call.location.start_offset]
      else return
      end
    end
    {updates:,dep:[klass.name,bind.value.name],op:tail.name,args:[],fallback:,
      guard:test.location.start_offset,site:tail.message_loc.start_offset,
      requires:"ordinary Array, same local with only recorded mutations, exact dispatch"}
  end

  def edge(klass,fn,path)
    return if fn.receiver || fn.parameters || !(Prism::StatementsNode === fn.body)
    method = ReaderBoot.resolve(klass,fn.name)
    return unless method && method.owner == klass && method.source_location == [path,fn.location.start_line]
    return guarded(klass,fn) if fn.body.body.size >= 3
    return unless fn.body.body.one?
    call = fn.body.body.first
    recovery = nil
    if Prism::RescueModifierNode === call
      recovery = case call.rescue_expression
      when Prism::NilNode then "nil"
      when Prism::IntegerNode then "::Integer"
      when Prism::StringNode then "::String"
      else return
      end
      call = call.expression
    end
    return unless Prism::CallNode === call && ReaderCycle.plain?(call.receiver)
    return if call.safe_navigation? || call.block
    args = call.arguments&.arguments || []
    if args.any?
      return unless args.one?
      case call.name
      when :first,:last,:fetch
        return unless Prism::IntegerNode === args.first
      when :join
        return unless Prism::StringNode === args.first
      else
        return
      end
    end
    return if call.name == :fetch && args.empty?
    return unless [:fetch,:compact,:first,:last,:length,:size,:empty?,:join,:reverse,:uniq].include?(call.name)
    count = args.first.value if Prism::IntegerNode === args.first
    {count:,recovery:,dep:[klass.name,call.receiver.name],op:call.name,args:args.map(&:slice),site:call.message_loc.start_offset,
      requires:"ordinary Array methods, exact receiver and source definitions"}
  end

  # With k single removals, every input longer than k retains at least
  # one original element until clear. The original elements form one
  # contiguous run even under reversal. Its length cannot otherwise
  # affect a first/last observation.
  def endpoints(members,updates,op)
    limit = 1 + updates.count { |action,*| [:shift,:pop].include?(action) }
    values = Set.new
    # Two indices delimit the live interval. Reverse only toggles
    # orientation. Reserve enough room for pushes in either direction.
    push_count = updates.count { |action,*| action == :push }
    slots = Array.new(limit + 2 * push_count)
    (1..limit).each do |length|
      lo = push_count
      hi = lo + length
      slots.fill(members,lo,length)
      reversed = false
      updates.each do |action,value,_|
        case action
        when :clear then hi = lo
        when :reverse! then reversed = !reversed
        when :shift,:pop
          next if lo == hi
          if (action == :shift) != reversed
            lo += 1
          else
            hi -= 1
          end
        when :push
          if reversed
            lo -= 1
            slots[lo] = [value]
          else
            slots[hi] = [value]
            hi += 1
          end
        else raise ArgumentError, action.inspect
        end
      end
      index = (op == :first) != reversed ? lo : hi - 1
      values.merge(lo == hi ? ["nil"] : slots.fetch(index))
    end
    values
  end

  def project(answer,edge)
    op,args,count,recovery = edge.values_at(:op,:args,:count,:recovery)
    return unless answer&.settled? && answer.values.size == 1
    type = RBS::Parser.parse_type(answer.values.first)
    return unless RBS::Types::ClassInstance === type && type.name.to_s == "::Array" && type.args.one?
    item = type.args.first
    members = (RBS::Types::Union === item ? item.types : [item]).map(&:to_s)
    return unless (members - %w[::Integer ::String nil]).empty?
    if op != :fetch && count&.negative?
      # The receiver may itself raise. Only a completed Array call is
      # guaranteed to fail here; no exception type is assumed upstream.
      return Inference::Answer.new(Set.new.freeze,Set[[:no_normal_exit,edge[:site]]].freeze) unless recovery
      return Inference::Answer.new(Set[recovery].freeze,Set.new.freeze)
    end
    if edge[:fallback]
      selected = endpoints(members,edge.fetch(:updates),op)
      return Inference::Answer.new(selected.add(edge[:fallback]).freeze,Set.new.freeze)
    end
    types = case op
    when :fetch then members
    when :first,:last then args.empty? ? members | ["nil"] : [type.to_s]
    when :reverse,:uniq then [type.to_s]
    when :join then ["::String"]
    when :length,:size then ["::Integer"]
    when :empty? then ["bool"]
    when :compact
      kept = members - ["nil"]
      return if kept.empty?
      ["::Array[#{kept.join(' | ')}]"]
    end
    types << recovery if recovery
    Inference::Answer.new(types.to_set.freeze,Set.new.freeze)
  end

  # A return type alone does not establish ownership. Use only methods
  # whose last operation allocates an unshared result on every normal path.
  def allocation(edge)
    return unless edge && !edge[:recovery]
    case edge[:op]
    when :map,:filter_map,:compact,:reverse,:uniq then edge[:op]
    when :first,:last then edge[:op] if edge[:count] && edge[:count] >= 0 && !edge[:recovery]
    end
  end

  def ownership(producer,answer,edge)
    fresh = allocation(producer) or return
    return unless answer.settled? && answer.values.one?
    type = RBS::Parser.parse_type(answer.values.first)
    return unless RBS::Types::ClassInstance === type && type.name.to_s == "::Array"
    item = type.args.fetch(0)
    elements = (RBS::Types::Union === item ? item.types : [item]).map(&:to_s)
    initial = elements.dup
    trace = edge.fetch(:updates).map do |op,value,site|
      elements = [] if op == :clear
      elements |= [value] if op == :push
      {site:,op:,possible_elements:elements.dup}
    end
    {fresh:,producer:edge[:dep],allocation_site:producer[:site],trace:,
      endpoint:endpoints(initial,edge[:updates],edge[:op]).to_a,
      requires:"fresh ordinary array, no escape or alias from allocation through last use"}
  end

  def propagate(edges,answers,evidence,projections:{})
    reverse = Hash.new { |h,k| h[k] = [] }
    edges.compact.each do |key,edge|
      reverse[edge[:dep]] << [key,edge]
      evidence << edge.merge(key:key)
    end
    queue = answers.keys.select { answers[_1].settled? }
    queue.each do |dep|
      reverse.fetch(dep,[]).each do |key,edge|
        next if answers[key].settled?
        if edge[:updates]&.any?
          certificate = ownership(edges[dep] || projections[dep],answers[dep],edge)
          next unless certificate
          evidence << {key:,ownership:certificate}
        end
        answer = project(answers[dep],edge)
        next unless answer
        answers[key] = answer
        queue << key if answer.settled?
      end
    end
  end
end
