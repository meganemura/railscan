# State pairs only. No program facts or checker diagnostics are overridden.
module MemoState
  module_function
  def step(state,action)
    tag,cell = state
    case action
    when :read
      cell==:unset ? [[tag,:empty],[tag,:object]] : [state]
    when :publish
      cell==:object ? [[:selected,cell]] : [state]
    when :other
      [[:other,cell]]
    when :reset
      [[:other,:unset]]
    when :evict
      [[tag,:unset]]
    when :unconditional
      [[:selected,cell]]
    else
      raise
    end
  end

  def explore(actions)
    paths = {[:other,:unset]=>[]}
    queue = paths.keys
    until queue.empty?
      state = queue.shift
      actions.each do |action|
        step(state,action).each do |next_state|
          next if paths.key?(next_state)
          paths[next_state] = paths.fetch(state)+[action]
          queue << next_state
        end
      end
    end
    paths
  end
end
