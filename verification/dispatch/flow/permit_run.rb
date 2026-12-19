# Execute the shop counterpart in a fresh process. Fixed role assignments
# are controls, never a restriction on the application's external callers.
require_relative "tail"
require_relative "router"
require File.join(File.expand_path(ARGV.fetch(0)), "permit_paths")
module Experiment
  module_eval(PermitPaths::SOURCE)
  module_eval(Router::SOURCE)
  class OtherWriterController < PermitPathController
    def install(value) = @_params = self
    def permit(*) = :foreign
  end
end

plain = Experiment::PermitPathController.new
child = Experiment::OtherWriterController.new
router = Experiment::PermitRouter.new
proof = Flow::Tail.new(Router::SOURCE, :known_hash).analyze
[[plain, child], [child, plain], [child, child], [plain, plain]].each do |a,b|
  [true,false].each do |flag|
    path = proof[:paths].fetch(proof[:paths].index { _1[:bits] == [flag, true, true] })
    receivers = []
    trace = TracePoint.new(:call) do |t|
      receivers << t.self if t.method_id == :known_hash
    end
    value = trace.enable { router.start(flag, a, b) }
    if flag
      raise unless receivers.one? && receivers.first.equal?([flag, a, b].fetch(path.fetch(:parameter)))
      raise unless a.equal?(child) ? value == :foreign : value.instance_of?(ActionController::Parameters)
    else
      raise unless !path[:send] && receivers.empty? && value.nil?
    end
  end
end
puts "8 Rails controls: 2 containers, 2 foreign, 4 skipped"
