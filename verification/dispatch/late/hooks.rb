require_relative "fixtures"
require_relative "paths"
require_relative "permit"
require_relative "../../../tmp/hooks/api_route"
require_relative "../../../tmp/hooks/api_effect"
require_relative "../../../tmp/hooks/permit_paths"

module DefinitionEffect
  module_function
  # No observation implies absence. A definition needs a separate
  # effect proof covering the installer and the hook over its interval.
  def gate(base,operations)
    reasons = base.fetch(:gaps).dup
    operations.each do |op|
      case op
      when :closed then next
      when :define then reasons << :unverified_definition_effect
      else reasons << :unknown_interval
      end
    end
    reasons << :missing_interval if operations.empty?
    {keep:base.fetch(:keep) && reasons.empty?, gaps:reasons.uniq}
  end

  def arm(object,key,enabled,&effect)
    object.define_singleton_method(:singleton_method_added) do |name|
      if key == name
        singleton_class.remove_method(:singleton_method_added)
        effect.call(self) if enabled
      end
    end
  end
end

return unless $PROGRAM_NAME == __FILE__
raise unless PermitPaths::SOURCE == PermitLate::FIX.fetch("source")
base_space = PermitPaths::Sandbox
base_space.module_eval(PermitPaths::SOURCE,"permit_paths_input.rb",1)
base = base_space::PermitPathController
outside = Object.new
def outside.permit(*) = :foreign
route = ApiRoute.calls(base.instance_method(:unknown_write))
change = ->(r) { r.define_singleton_method(:install) { |_| :ignored } }
factory = Prism.parse_file(__FILE__).value.breadth_first_search do |n|
  Prism::LambdaNode === n && n.location.start_line == change.source_location.last
end
raise unless ApiEffect.direct(factory,route) == :writer
# Two histories even a hook sample at callback entry cannot distinguish.
snapshots = []
[false,true].each do |armed|
  obj = base.new
  sample = -> { [ApiRoute.extract(base,obj.singleton_class,:unknown_write).fetch(:steps),ApiEffect.hook_sample(obj)] }
  steps = [sample.call]
  actual = obj.unknown_write do |r|
    DefinitionEffect.arm(r,:install,armed) { |x| x.instance_variable_set(:@_params,outside) }
    change.call(r)
    steps << sample.call
  end
  steps << sample.call
  raise unless steps.all? { |_,hooks| hooks.values.all? }
  raise unless armed ? actual == :foreign : ActionController::Parameters === actual
  snapshots << steps
  raise if DefinitionEffect.gate({keep:true,gaps:[]},[:define])[:keep]
end
raise unless snapshots.first == snapshots.last
warn "PermitPaths: paired snapshots including hook samples equal"

facts = Late::REQUIRED + [Late::FORWARD]
stats = Hash.new(0)
[:immediate,:delayed,:replay,:discard].each do |kind|
  host = Late.host(kind)
  corpus("each").each_with_index do |src,i|
    proof = LatePaths.new(src,host).check(facts:)
    closed = DefinitionEffect.gate(proof,[:closed])
    safe = exercise(src,host).all?(:ticket)
    raise unless closed[:keep] == safe
    stats[[kind,:closed]] += 1 if safe
    # Wrap the very same fire operation; the unknown definition runs
    # after the last pop/reset, before the read. Store the caller binding
    # via &block in the recipient, without TracePoint or caller inspection.
    stored = host.sub(/def each(?:\(&block\))?;/,"def each(&block); @capture = block;")
    exposed = stored.sub("def fire;", "def underlying_fire;").sub(/; end\z/, <<~RUBY)
      ; def fire
          underlying_fire
          DefinitionEffect.arm(self,:marker,@armed) { @capture.binding.local_variable_get(:a) << self }
          define_singleton_method(:marker) { nil }
        end
      end
    RUBY
    changed = LatePaths.new(src,exposed).check(facts:)
    raise if changed[:keep]
    raise unless LatePaths.new(src,stored).check(facts:)[:keep] == safe
    pair = []
    [false,true].each do |armed|
      space = Module.new
      space.module_eval("class Ticket; end; #{exposed}; class Relay; #{src}; end")
      feed = space::Feed.new
      relay = space::Relay.new
      seen = []
      relay.define_singleton_method(:consume) { |x| seen << x }
      feed.instance_variable_set(:@armed,armed)
      snapshot = -> { [feed.method(:each).source_location,feed.method(:fire).source_location,
                        ApiEffect.hook_sample(feed)] }
      before = snapshot.call
      relay.run(feed)
      pair << [before,snapshot.call]
      ok = seen.any? && seen.all? { |x| space::Ticket === x }
      raise unless ok == (!armed && safe)
      stats[[kind,:naive_wrong]] += 1 if closed[:keep] && !ok
      # The wrapper and trace are outside the closed source. Never pass
      # a prior source-only verdict through this gate unchanged.
      guarded = DefinitionEffect.gate(proof,[:unknown_interval,:define])
      raise if guarded[:keep]
      stats[[kind,:held_safe]] += 1 if ok
      puts JSON.generate(i:,kind:,armed:,ok:,guarded:,sha:changed[:sha])
    end
    raise unless pair.first == pair.last
  end
end
warn stats.inspect
