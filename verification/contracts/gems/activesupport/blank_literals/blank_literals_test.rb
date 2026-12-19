# frozen_string_literal: true

# What the blank literals contract writes on a made-up run, and that it
# writes nothing when no conformance ran or when the conformance saw
# another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "blank_literals"

class BlankLiteralsTest < Minitest::Test
  include Contracts::ContractCase

  SAMPLE = <<~RUBY
    class NilClass
      def blank? = true
      def present? = false
    end
    class FalseClass
      def blank? = true
      def present? = false
    end
    class TrueClass
      def blank? = false
      def present? = (false || true) && true
    end
  RUBY

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { Contracts::BlankLiterals::FILE => { gem: "activesupport-0.0.0", sha256: "f" * 64, **Contracts::BlankLiterals.bodies(SAMPLE) } }.freeze
  SEEN = Contracts::BlankLiterals::SEEN.transform_keys(&:to_sym)

  def test_nil_false_and_true_get_their_literals
    text, report = written("blank_literals", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert report[:written]
    assert_includes text, "class ::NilClass\n  def blank?: () -> true\n  def present?: () -> false\nend\n"
    assert_includes text, "class ::FalseClass\n  def blank?: () -> true\n  def present?: () -> false\nend\n"
    assert_includes text, "class ::TrueClass\n  def blank?: () -> false\n  def present?: () -> true\nend\n"
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("blank_literals", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    seen = SEEN.merge(gave: SEEN[:gave].merge("NilClass" => [false, true]))
    assert_raises(RuntimeError) { written("blank_literals", text: BEFORE, sources: SOURCES, seen:) }
  end

  def test_closed_expressions_only
    ["!false", "true || send(:x)", "(side_effect; true)", "nil", "true if ok"].each do |expr|
      assert_nil Contracts::BlankLiterals.bodies(SAMPLE.sub("= true", "= #{expr}"))
    end
    assert_nil Contracts::BlankLiterals.bodies(SAMPLE.sub("blank?", "blank?(x)"))
    assert_nil Contracts::BlankLiterals.bodies(SAMPLE.sub("def present? = false", ""))
    assert_nil Contracts::BlankLiterals.bodies(SAMPLE + "class NilClass; if flag; def blank? = false; end; end")
    assert_nil Contracts::BlankLiterals.bodies(SAMPLE + "class NilClass; def blank? = true; end")
  end

  def test_certificate_compares_each_declaration_with_its_body
    source = Contracts::BlankLiterals.bodies(SAMPLE)
    sources = { Contracts::BlankLiterals::FILE => source }
    text, report = written("blank_literals", sources:, seen: SEEN)
    changed = Contracts::BlankLiterals.bodies(SAMPLE.sub("&& true", "&& false"))
    assert_certificate(
      wrong_type: { signature: text.sub("() -> true", "() -> false") },
      wrong_body: { evidence: report.merge(sources: { Contracts::BlankLiterals::FILE => changed }) }
    ) do |signature: text, evidence: report|
      certified("blank_literals", report: evidence, signatures: signature)
    end
    assert_raises(KeyError) { certified("blank_literals", report:, signatures: text.sub("() -> true", "(Integer) -> true")) }
    assert_raises(RuntimeError) { certified("blank_literals", report:, signatures: "") }
    assert_raises(RuntimeError) { certified("blank_literals", report:, signatures: text.sub("() -> true", "() -> true | ...")) }
    assert_raises(RuntimeError) { written("blank_literals", sources: { Contracts::BlankLiterals::FILE => changed }, seen: SEEN) }
  end
end
