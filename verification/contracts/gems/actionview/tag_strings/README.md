# Tag strings

What a view's `content_tag` and `link_to` give: the string of the tag that Action View's tag builder marks html_safe, an `ActiveSupport::SafeBuffer`.

## What it gives

- `content_tag` ends, with a block or without, in `tag_builder.content_tag_string`. That method's last statement is an interpolated String with `html_safe`, and Active Support's `String#html_safe` makes a new `ActiveSupport::SafeBuffer` of it. Escaping and the tag's options change only what the string holds.
- `tag_builder` gives the builder it keeps in `@tag_builder`, which it makes once with `TagBuilder.new(self)`.
- `link_to` ends in `content_tag("a", name || url, html_options, &block)`, so it gives what `content_tag` gives.

## What the gem ships

- `ActionView::Helpers::TagHelper#content_tag` and `ActionView::Helpers::UrlHelper#link_to` return `::ActiveSupport::SafeBuffer`. Every parameter and the block stay untyped: the type says only what kind of string comes back, not what it holds.
- A helper module's views answer these methods through the other helper modules they mix in. The signature of the views of a helper module writes the type where exactly one of those modules defines the method and no `helper_method` gives the name; with several, the order the views mix them in decides which def runs.

## What it stands on

- The marker lines of `stands_on` in the locked actionview: both ends of `content_tag`, `tag_builder`, the last statement of `TagBuilder#content_tag_string`, and the last statement of `link_to`.
- The marker line in the locked activesupport: `String#html_safe`.
- `tag_strings_conformance.rb` makes a view with `ActionView::Base.empty` and writes tags with content that needs escaping, escaping turned off, a block, no content, and links with a name, with a URL alone, and with a block. It sees that each call gives an `ActiveSupport::SafeBuffer`, that content is escaped unless the call says not to, and that the methods it called are the locked Action View's.

## What it assumes

- No file of the app writes `@tag_builder` on a view, so `tag_builder` gives Action View's builder. A write of it takes the type of `content_tag` away (`keeps:`), and `link_to` falls with it, since its `by:` names `content_tag`.
- No module of the app answers `content_tag` or `tag_builder` ahead of Action View's (`calls:`), and none answers `link_to` ahead of it.

The contract has no Lean model: the type is the class of one return value, which the conformance sees on each path.
