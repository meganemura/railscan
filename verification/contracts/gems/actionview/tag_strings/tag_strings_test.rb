# frozen_string_literal: true

# What the tag strings contract writes on a made-up run, and that it
# writes nothing with no helper module or no SafeBuffer in the
# signatures, when no conformance ran, or when the conformance saw
# another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "tag_strings"

class TagStringsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::ActiveSupport::SafeBuffer < ::String\nend\n"
  HELPERS = "#{BEFORE}module ::ActionView::Helpers::TagHelper\nend\nmodule ::ActionView::Helpers::UrlHelper\nend\n".freeze
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/action_view/helpers/tag_helper.rb" => { gem: "actionview-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::TagStrings::SEEN.transform_keys(&:to_sym)

  def test_the_helpers_give_a_safe_buffer
    text, report = written("tag_strings", text: HELPERS, sources: SOURCES, seen: SEEN)
    assert report[:written]
    assert_includes text, "module ::ActionView::Helpers::TagHelper\n  def content_tag: (untyped name, ?untyped content_or_options_with_block, " \
                          "?untyped options, ?untyped escape) ?{ (?) -> untyped } -> ::ActiveSupport::SafeBuffer\nend\n"
    assert_includes text, "module ::ActionView::Helpers::UrlHelper\n  def link_to: (?untyped name, ?untyped options, ?untyped html_options) " \
                          "?{ (?) -> untyped } -> ::ActiveSupport::SafeBuffer\nend\n"
    assert_equal Contracts::TagStrings.assumptions, report[:assumptions]
  end

  def test_no_helper_or_no_safe_buffer_leaves_the_signatures_as_they_are
    text, = written("tag_strings", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    bare = HELPERS.delete_prefix(BEFORE)
    text, = written("tag_strings", text: bare, sources: SOURCES, seen: SEEN)
    assert_equal bare, text
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [HELPERS, { unresolved: "no conformance ran" }], written("tag_strings", text: HELPERS)
  end

  def test_another_answer_of_the_gems_stops_the_run
    seen = { classes: SEEN[:classes].merge("ActionView::Helpers::UrlHelper#link_to" => "String") }
    assert_raises(RuntimeError) { written("tag_strings", text: HELPERS, sources: SOURCES, seen:) }
  end
end
