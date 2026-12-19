# frozen_string_literal: true
require "json"

# Require after sigfactory on PR 8 or newer, before running the normal pipeline.
# Only consult the existing overload decisions. Do not invoke the builder again.
module OverloadTrace
  KEY = :sigfactory_overload_trace_frames

  def self.frames
    Thread.current[KEY] ||= []
  end

  module Project
    private

    def overload_by_untyped?(node, typing, block: false)
      stack = OverloadTrace.frames
      stack.push({node:node})
      begin
        super
      ensure
        stack.pop
      end
    end

    def overloads_of(member, name = nil)
      result = super
      frame = OverloadTrace.frames.last
      frame[:target] = [member,name,result] if frame
      result
    end
  end

  def self.describe(overloads,shape)
    rows = overloads.map { |o| [o.returns,Sigfactory::Overloads.reachable?(o,shape)] }
    reached = rows.filter_map { |t,yes| t if yes }.uniq
    reason = if reached.include?("<unread>")
      "unread"
    elsif reached.empty?
      "no_shape"
    elsif reached.any? { _1.start_with?("<generic ") }
      "generic"
    elsif reached.size > 1
      "disagreement"
    else
      "uniform"
    end
    {reason:,rows:,shape:shape.to_h}
  end

  def self.record(overloads,shape,decision)
    frames = self.frames
    member,name,actual = frames.last&.dig(:target)
    return unless actual.equal?(overloads)
    path = frames.filter_map do |frame|
      n = frame[:node]
      next unless n.respond_to?(:loc) && (loc = n.loc&.expression)
      [loc.source_buffer.name,loc.line,loc.column,loc.last_line,loc.last_column,n.type]
    end
    row = describe(overloads,shape).merge(path:,name:name.to_s,open_member:member.overloading?,decision:)
    File.open(ENV.fetch("OVERLOAD_TRACE"),"a") { _1.write(JSON.generate(row)+"\n") }
  end

  module Decision
    def agree?(overloads,call)
      result = super
      begin
        OverloadTrace.record(overloads,call,result)
      rescue StandardError => e
        warn "overload trace unavailable: #{e.class}"
      end
      result
    end
  end

  def self.install
    raise "need PR 8" unless Sigfactory::Project.instance_method(:overloads_of).parameters.size == 2
    Sigfactory::Project.prepend(Project)
    Sigfactory::Overloads.singleton_class.prepend(Decision)
  end
end

OverloadTrace.install if ENV["OVERLOAD_TRACE"]
