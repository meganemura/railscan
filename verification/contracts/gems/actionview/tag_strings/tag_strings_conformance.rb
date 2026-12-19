# frozen_string_literal: true

# Makes a view in the booted application and writes tags with it, as a
# template does. It hands the contract the class of what each method the
# contract types gave, with a block and without.

require_relative "../../../conformance"

Contracts::Conformance.run("tag_strings", plan: :required) do |check|
  require "action_view"

  view = ActionView::Base.empty
  classes = check.observing do
    plain = view.content_tag(:span, "<b>", class: "note")
    raw = view.content_tag(:span, "<b>", nil, false)
    blocked = view.content_tag(:div, class: "box") { "inside" }
    empty = view.content_tag(:p)
    link = view.link_to("Parcels", "/parcels", class: "nav")
    bare = view.link_to(nil, "/parcels")
    blocked_link = view.link_to("/parcels") { "Parcels" }
    check.holds("content_tag gives a SafeBuffer for every content, escaped or not, and with no content") do
      [plain, raw, blocked, empty].all? { _1.instance_of?(ActiveSupport::SafeBuffer) }
    end
    check.holds("content_tag escapes what it is given unless told not to") { plain.include?("&lt;b&gt;") && raw.include?("<b>") }
    check.holds("link_to gives a SafeBuffer with a name, with a url alone, and with a block") do
      [link, bare, blocked_link].all? { _1.instance_of?(ActiveSupport::SafeBuffer) } && link.include?('href="/parcels"')
    end
    check.holds("content_tag, tag_builder, and link_to are the methods of the locked Action View") do
      helpers = File.join(Gem.loaded_specs.fetch("actionview").full_gem_path, "lib/action_view/helpers")
      tag = view.method(:content_tag)
      builder = view.class.instance_method(:tag_builder)
      link_to = view.method(:link_to)
      tag.owner == ActionView::Helpers::TagHelper && tag.source_location&.first == File.join(helpers, "tag_helper.rb") &&
        builder.owner == ActionView::Helpers::TagHelper && link_to.owner == ActionView::Helpers::UrlHelper &&
        link_to.source_location&.first == File.join(helpers, "url_helper.rb")
    end
    { "ActionView::Helpers::TagHelper#content_tag" => plain.class.name, "ActionView::Helpers::TagHelper#content_tag {}" => blocked.class.name,
      "ActionView::Helpers::UrlHelper#link_to" => link.class.name, "ActionView::Helpers::UrlHelper#link_to {}" => blocked_link.class.name }
  end
  check.saw(classes:)
end
