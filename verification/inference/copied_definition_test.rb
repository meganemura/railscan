# frozen_string_literal: true
require_relative "copied_definition"
require "minitest/autorun"
require "tempfile"

class CopiedDefinitionTest < Minitest::Test
  def test_redefinition_does_not_retarget_a_copy
    source = <<~APP
      class CopiedDefinitionTest::Snapshot
        def label = "old"
        alias saved label
        alias again saved
        def label = 3
      end
    APP
    Tempfile.create(["snapshot",".rb"]) do |file|
      file.write(source)
      file.flush
      sandbox = Object
      sandbox.module_eval(source,file.path,1)
      klass = CopiedDefinitionTest::Snapshot
      assert_equal 3,klass.new.label
      assert_equal "old",klass.new.again
      aliases = CopiedDefinition.capture(klass,file.path)
      cls = Prism.parse(source).value.statements.body.first
      assert_nil CopiedDefinition.lookup(source,cls,:saved,aliases.transform_values { _1.merge("owner"=>"Other") })
      assert_equal 2,CopiedDefinition.lookup(source,cls,:again,aliases).location.start_line
      assert_nil CopiedDefinition.lookup(source+"\n",cls,:again,aliases)
      assert_nil CopiedDefinition.lookup(source,cls,:saved,{})
      assert_nil CopiedDefinition.lookup(source,cls,:label,aliases)
    ensure
      CopiedDefinitionTest.send(:remove_const,:Snapshot) if CopiedDefinitionTest.const_defined?(:Snapshot,false)
    end
  end
end
