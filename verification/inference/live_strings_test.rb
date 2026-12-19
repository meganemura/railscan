# frozen_string_literal: true

# A method owner, name, file and line need not identify the active code.
require "minitest/autorun"
require_relative "live_strings"
require_relative "string_certificates"

class LiveStringsTest < Minitest::Test
  def test_unchanged_source_location_and_changed_result
    shelf = Class.new do
      def label(item) = "item #{item}"
    end
    original = shelf.instance_method(:label)
    assert Inference::LiveStrings.proof(original)
    path, line = original.source_location
    shelf.class_eval("def label(item) = 17", path, line)
    replacement = shelf.instance_method(:label)
    assert_equal original.source_location.take(2), replacement.source_location.take(2)
    assert_equal 17, shelf.new.label(nil)
    refute Inference::LiveStrings.proof(replacement)
    refute Inference::LiveStrings.proof(Integer.instance_method(:to_s))
  end

  def test_an_override_does_not_change_the_ancestor
    shelf = Class.new do
      def label = "item"
    end
    original = shelf.instance_method(:label)
    assert_empty Sigfactory::Definitions.ahead(shelf, :label)
    other = Class.new(shelf) do
      def label = false
    end
    assert_equal original, shelf.instance_method(:label)
    assert_equal false, other.new.label
    refute_empty Sigfactory::Definitions.ahead(shelf, :label)
  end

  def test_binary_archive_default_and_magic_encoding_keep_offsets
    ["def label\n \"box\"\nend\n/\\p{letter}/\n".b,
     "# coding: ISO-8859-1\ndef label\n \"\xE9\"\nend\n".b].each do |source|
      tree = Prism.parse(source)
      assert tree.success?
      assert Inference::StringExits.new(source, "box.rb").proof(tree.value.statements.body.first)
      assert_equal Encoding::BINARY, source.encoding
    end
  end

  def test_control_edges_survive_translation
    code = [[:putstring, "a"], 3, :RUBY_EVENT_RETURN, :label_6, [:leave]]
    assert_equal %w[.make .label .leave], Inference::StringCertificates.tape(code)
    refute Inference::StringExits.check(code)
    assert_raises(RuntimeError) { Inference::StringCertificates.tape([[:throw, 1]]) }
  end
end
