# frozen_string_literal: true
module RestExitClosure
  module_function

  # Only exact, single-expression delegation. No inference from a cycle
  # unless it is reached from an independently derived normal result.
  def propagate(owner,local,positions,state,proof)
    reverse = Hash.new { |h,k| h[k] = [] }
    local.each do |m|
      name = m[:key].last
      next unless m[:types]&.last == "untyped" && state.key?([owner,:forward,name])
      b = m[:node].body
      next unless Prism::StatementsNode === b && b.body.one?
      n = b.body.first
      next unless Prism::CallNode === n && !n.receiver && !n.safe_navigation? && !n.block &&
        n.arguments&.arguments&.all? { Prism::LocalVariableReadNode === _1 }
      next unless state.key?([owner,:forward,n.name]) && ArrayReader.reached?(positions,m[:path],n,"#{owner}##{n.name}")
      reverse[n.name] << [name,m.values_at(:path,:sha,:site)]
    end
    work = state.keys.filter_map { |o,k,n| n if o == owner && k == :return }
    work.each do |callee|
      value = state.fetch([owner,:return,callee])
      reverse[callee].each do |name,source|
        key = [owner,:return,name]
        next if state.key?(key)
        state[key] = value
        (proof[:closure] ||= []) << {callee:,name:,source:,value:}
        work << name
      end
    end
  end
end
