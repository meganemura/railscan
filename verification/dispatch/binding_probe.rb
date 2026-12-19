# Shop counterexample only. Evaluating fixed text in a binding is an
# intrusive diagnostic and is never appropriate for arbitrary app input.
require "json"
require "digest"
one = File.expand_path(ARGV.fetch(0))
require File.join(one, "permit_paths")
require File.join(one, "permit_refinement")

module BindingProbe
  PLAIN = binding
end

# A new lexical scope matters. A binding made before using in the same
# scope can still reflect the later activation.
module BindingProbe
  using PermitRefinement::Alternate
  REFINED = binding
end

module BindingProbe
  FILE = "same_controller.rb"
  SOURCE = PermitPaths::SOURCE
  def self.scopes(context)
    context.eval("::Module.used_refinements").map(&:to_s).uniq.sort
  end

  def self.retain(receiver)
    bound = receiver.method(:clean)
    unbound = receiver.class.instance_method(:clean)
    symbol = :clean.to_proc
    {bound: bound, as_proc: bound.to_proc, unbound: -> { unbound.bind_call(receiver) },
     delayed: -> { receiver.clean }, symbolic: -> { symbol.call(receiver) },
     send: -> { receiver.public_send(:clean) }}
  end

  def self.run
    records = []
    events = []
    methods = []
    compiled = TracePoint.new(:script_compiled) do |t|
      next unless t.instruction_sequence.path == FILE
      raise unless t.eval_script == SOURCE
      records << [t.path, t.lineno, scopes(t.binding)]
    end
    calls = TracePoint.new(:call) do |t|
      next unless t.path == FILE && t.method_id == :clean
      events << scopes(t.binding)
    end
    callbacks = {}
    outcomes = []
    compiled.enable do
      calls.enable do
        [PLAIN, REFINED, PLAIN].each do |context|
          eval(SOURCE, context, FILE, 1)
          receiver = PermitPathController.new
          methods << receiver.method(:clean)
          outcomes << receiver.known_hash
          if context.equal?(REFINED)
            # The same receiver survives restoration. Freeze the local
            # binding to it in a separate frame.
            callbacks = retain(receiver)
          end
        end
        # After restoring the ordinary class entry, an old bound method
        # can still invoke the previously installed refined body.
        callbacks.each_value { |callback| outcomes << callback.call }
      end
    end
    standard = outcomes.map { _1.instance_of?(ActionController::Parameters) }
    raise unless standard == [true, false, true, false, false, false, true, true, true]
    raise unless outcomes.values_at(1, 3, 4, 5) == [:foreign] * 4
    raise unless records.size == 3 && records.uniq.one? && records.first.last.empty?
    raise unless events.map(&:empty?) == standard
    code = methods.map { RubyVM::InstructionSequence.of(_1) }
    raise unless methods.map(&:source_location).uniq.one?
    raise unless code.uniq.size == 3 && code.map(&:to_a).uniq.one?
    {source: Digest::SHA256.hexdigest(SOURCE), compile_sites: records.uniq.size,
     distinct_iseqs: code.uniq.size, distinct_arrays: code.map(&:to_a).uniq.size,
     callbacks: callbacks.keys.zip(standard.drop(3)).to_h, refined_at_entry: events.map { !_1.empty? }, standard:, certified: false}
  end
end

puts JSON.generate(BindingProbe.run)
