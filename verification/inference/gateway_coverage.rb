# frozen_string_literal: true
# Index observed competitors per receiver. Absence in a boot is not
# proof against an unobserved subclass or later redefinition.
class GatewayCoverage
  attr_writer :lookup
  def initialize(facts,writer)
    @chains = {}
    @ahead = {}
    @methods = Hash.new { |h,k| h[k] = Set.new }
    facts.namespaces.each do |space|
      @chains[space.name] = writer.lineage([space.name])
      (space.defined_methods + space.generated_methods).each do |m|
        @methods[space.name] << m.name.to_sym unless m.singleton
      end
    end
    facts.patches.each do |patch|
      (patch.defined_methods + patch.library_methods).each do |m|
        @methods[patch.name] << m.name.to_sym unless m.singleton
      end
    end
  end

  def record(owner, name, classes)
    @ahead[[owner,name.to_sym]] = classes
  end

  def direct_only?(owner,selector)
    @ahead.key?([owner.delete_prefix("::"),selector])
  end

  def check(host, selector, accepted)
    return unless host
    own = host.delete_prefix("::")
    return unless @chains.key?(own)
    accepted = accepted.delete_prefix("::")
    paths = @chains.select { |_,lineage| lineage.include?(own) }
    return if paths.empty?
    if @lookup
      ahead = @ahead.fetch([accepted,selector],[])
      return unless (ahead & paths.keys).empty?
      return unless ahead.all? { |name| @chains.key?(name) && !@chains.fetch(name).include?(own) }
      observed = paths.keys.to_h { |receiver| [receiver,@lookup.dig(receiver,selector.to_s)] }
      return unless observed.values.all? { |chain| chain && chain.first == [accepted,selector.to_s] }
      return {host:,selector:,accepted:,ahead:,observed:}
    end
    return if paths.values.flatten.uniq.any? { |mod| mod != accepted && @methods[mod].include?(selector) }
    {host:,selector:,accepted:,paths:}
  end
end
