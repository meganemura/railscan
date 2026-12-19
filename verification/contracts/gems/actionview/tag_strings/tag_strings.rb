# frozen_string_literal: true

# The contract of the tags a view writes: `content_tag` and `link_to` give
# the ActiveSupport::SafeBuffer that the tag builder marks html_safe.
# README.md beside this file says what it stands on.
#
# Boundary: this file reads what the conformance saw and writes
# signatures. It loads no gem of the application;
# tag_strings_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class TagStrings < Contract
    about "The tags a view writes: content_tag gives the string of the tag that the tag builder marks html_safe, an " \
      "ActiveSupport::SafeBuffer, with a block or without, and link_to gives the a tag that content_tag writes."
    after "helper_methods"

    stands_on "actionview",
      "lib/action_view/helpers/tag_helper.rb" => [
        "ActionView::Helpers::TagHelper#content_tag: tag_builder.content_tag_string(name, capture(&block), options, escape)",
        "ActionView::Helpers::TagHelper#content_tag: tag_builder.content_tag_string(name, content_or_options_with_block, options, escape)",
        "ActionView::Helpers::TagHelper#tag_builder: @tag_builder ||= TagBuilder.new(self)",
        "ActionView::Helpers::TagHelper::TagBuilder#content_tag_string: \"<\#{name}\#{tag_options}>\#{PRE_CONTENT_STRINGS[name]}\#{content}</\#{name}>\".html_safe"
      ],
      "lib/action_view/helpers/url_helper.rb" => [
        "ActionView::Helpers::UrlHelper#link_to: content_tag(\"a\", name || url, html_options, &block)"
      ]
    stands_on "activesupport",
      "lib/active_support/core_ext/string/output_safety.rb" => ["String#html_safe: ActiveSupport::SafeBuffer.new(self)"]
    at_run_time "the tag's name, its content, and its options", free: "content_tag and link_to take any name, content, " \
      "options, and block, and the type says only that they give a SafeBuffer, not what it holds"
    # It makes a view in the booted application and writes tags with it.
    observed_by "tag_strings_conformance"
    assumes "no file of the application writes @tag_builder on a view"

    SAFE = "::ActiveSupport::SafeBuffer"
    CONTENT_TAG = "(untyped name, ?untyped content_or_options_with_block, ?untyped options, ?untyped escape) ?{ (?) -> untyped } -> #{SAFE}"
    LINK_TO = "(?untyped name, ?untyped options, ?untyped html_options) ?{ (?) -> untyped } -> #{SAFE}"
    TAG_HELPER = "ActionView::Helpers::TagHelper#content_tag"

    # content_tag gives what the tag builder's content_tag_string gives on
    # each of its two ends, a String that html_safe makes a SafeBuffer. A
    # helper of the app's that answers tag_builder ahead of Action View's
    # can hand back another builder, so it takes the type away, and so
    # does a write of the variable tag_builder keeps its builder in.
    gives TAG_HELPER, CONTENT_TAG,
      by: [TAG_HELPER, "ActionView::Helpers::TagHelper#tag_builder", "ActionView::Helpers::TagHelper::TagBuilder#content_tag_string", "String#html_safe"],
      keeps: "@tag_builder", calls: ["ActionView::Helpers::TagHelper#tag_builder"]

    # link_to ends with content_tag, so a content_tag of the app's ahead of
    # Action View's takes this type away too, and so does whatever takes
    # content_tag's type away, a write of @tag_builder included: by: names
    # that member.
    gives "ActionView::Helpers::UrlHelper#link_to", LINK_TO,
      by: ["ActionView::Helpers::UrlHelper#link_to", TAG_HELPER, "ActionView::Helpers::TagHelper#tag_builder",
           "ActionView::Helpers::TagHelper::TagBuilder#content_tag_string", "String#html_safe"],
      calls: [TAG_HELPER, "ActionView::Helpers::TagHelper#tag_builder"]

    # What the conformance must see: the class of what each typed method
    # gave, with a block and without.
    CLASSES = {
      TAG_HELPER => "ActiveSupport::SafeBuffer", "#{TAG_HELPER} {}" => "ActiveSupport::SafeBuffer",
      "ActionView::Helpers::UrlHelper#link_to" => "ActiveSupport::SafeBuffer", "ActionView::Helpers::UrlHelper#link_to {}" => "ActiveSupport::SafeBuffer"
    }.freeze
    SEEN = { "classes" => CLASSES }.freeze

    def self.write(page)
      page.observed(**SEEN)
      return unless page.text.include?("class #{SAFE} ")

      if page.text.match?(/^module ::ActionView::Helpers::TagHelper\b/)
        page.add("module ::ActionView::Helpers::TagHelper\n  def content_tag: #{CONTENT_TAG}\nend\n")
      end
      return unless page.text.match?(/^module ::ActionView::Helpers::UrlHelper\b/)

      page.add("module ::ActionView::Helpers::UrlHelper\n  def link_to: #{LINK_TO}\nend\n")
    end
  end
end
