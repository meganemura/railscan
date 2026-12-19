# frozen_string_literal: true
require_relative "effective_slots"
require "tmpdir"
require "minitest/autorun"

class EffectiveSlotsTest < Minitest::Test
  def test_direct_lookup_and_anonymous
    sig = <<~RBS
      interface _Entry
        def item: (*String, **Integer) -> String?
        def other: () -> Array[untyped]
      end
      class Example
        include _Entry
      end
    RBS
    env = Dir.mktmpdir do |tmp|
      File.write(File.join(tmp,"item.rbs"),sig)
      loader = RBS::EnvironmentLoader.new
      loader.add(path:Pathname(tmp))
      RBS::Environment.from_loader(loader)
    end
    builder = RBS::DefinitionBuilder.new(env:env.resolve_type_names)
    methods = builder.build_instance(RBS::TypeName.parse("::Example")).methods
    item = methods[:item].defs
    assert_equal "::String",EffectiveSlots.classify(item,"*")[:rows].first[:type]
    assert_equal "::Integer",EffectiveSlots.classify(item,"**")[:rows].first[:type]
    assert_equal "candidate",EffectiveSlots.classify(item,"return")[:status]
    assert_equal "unresolved",EffectiveSlots.classify(methods[:other].defs,"return")[:status]
    assert_equal "missing",EffectiveSlots.classify(item,"unknown")[:status]
  end
end
