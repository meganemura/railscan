# frozen_string_literal: true
# Run in the isolated in-memory Domain environment supplied by 1526.
require "digest"
trial, root, generator, mode = ARGV
src = File.binread(trial)
abort unless Digest::SHA1.hexdigest("blob #{src.bytesize}\0#{src}") == "96896798994be16492649214278c606644ff76d8"
ARGV.replace([root, mode, "original"])
eval(src.split(/^class Runner$/).first, TOPLEVEL_BINDING, trial)
load generator
f = FactoryBot.factories.find(:domain)
config = FactoryBot::Internal.configuration
# These identity tests can refute the premise. They cannot prove the
# configuration was unmodified or that dispatch remains stable.
[[], [:github_with_selector]].each do |traits|
  factory = f.with_traits(traits)
  factory.compile
  raise unless factory.send(:compiled_constructor).equal?(config.constructor) &&
    factory.send(:compiled_to_create).equal?(config.to_create) &&
    factory.build_class.equal?(Domain) &&
    Domain.method(:new).owner == ActiveRecord::Inheritance::ClassMethods &&
    FactoryBot::Internal.strategy_by_name(:create).equal?(FactoryBot::Strategy::Create)
end
[[:delete, false, false], [:clear_key, true, true]].each do |effect, saved, missing|
  Domain.transaction do
    obj = FactoryBot.create(:domain, :github_with_selector) do |d|
      raise unless d.persisted? && d.id
      effect == :delete ? d.delete : d.id = nil
    end
    raise unless obj.instance_of?(Domain) && obj.persisted? == saved && obj.id.nil? == missing
    warn [mode,effect,obj.persisted?,obj.id.nil?].inspect
    raise ActiveRecord::Rollback
  end
end
