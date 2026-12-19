# frozen_string_literal: true

require_relative "nullable_frames"

# For the forwarding shape in GuardedProjection, the two formal types
# must contain one another at the two unconditional checker transfers.
# Keep the reachable relation and the accepted input contract separate.
class AdmissibleFrames < NullableFrames
  Evidence = Data.define(:reachable, :permitted)

  def validate(permitted, relay: :carry, forward: :visit)
    return unless permitted.keys.sort == [relay.to_s, forward.to_s].sort && relay != forward
    enter(:start, [:external, :external])
    actual = permitted.to_h { |name, _| [name, @inputs.fetch(name).dup] }
    return unless actual[relay.to_s] == permitted[relay.to_s] && actual[forward.to_s].subset?(actual[relay.to_s])
    return unless permitted[forward.to_s] == permitted[relay.to_s]
    return unless permitted[relay.to_s].include?("::#{@constructor}")
    # Re-run the bodies for every newly permitted input, including the
    # Boolean product no actual invocation might have supplied.
    permitted[forward.to_s].each { |item| enter(forward, [item]) }
    permitted[relay.to_s].each do |item|
      [true, false].each { |again| enter(relay, [item, again]) }
    end
    return unless permitted.all? { |name, values| @inputs.fetch(name) == values }
    Evidence.new(actual, permitted)
  rescue Unsupported, KeyError
    nil
  end
end
