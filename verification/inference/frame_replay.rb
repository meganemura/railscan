# frozen_string_literal: true

require_relative "forward_audit"

module Inference
  module FrameReplay
    module_function

    def run(audit)
      contexts = []
      ForwardAudit.compare(audit, contexts:)
      frames = contexts.flat_map { |c| [c.caller, *c.required] }.uniq
      network = ProjectionNetwork.new(contexts, stable_frames: frames)
      first = contexts.fetch(0)
      stable = frames.to_set
      [first.caller, first.required.first, first.caller, first.required.first].map do |id|
        stable.delete(id) unless stable.add?(id)
        touched = network.update(id => stable.include?(id))
        network.verify!
        values = contexts.map do |c|
          fresh = ProjectionCalls.solve(c.caller, c.call, c.witnesses, c.evidence, c.required,
                                        c.inputs, stable_frames: stable.to_a)
          value = network.result(c.id)
          raise "context mismatch" unless fresh.result == value
          value
        end
        { frame: id.first, touched: touched.size, held: values.count(nil) }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(Inference::FrameReplay.run(JSON.parse(File.read(ARGV.fetch(0)))))
end
