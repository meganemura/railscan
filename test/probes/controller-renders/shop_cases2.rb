# An ERB template's compiled method returns what a `return` in the
# template gives, and render passes that value on, so a render of such a
# template, or of an inline text with one, gives no String.
# The values are what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n",
    "app/controllers/es_controller.rb" => "class EsController < ApplicationController\n  def e0 = render(plain: \"x\")\n  def e1 = render(\"ret\", layout: false)\n  def e2 = render(inline: \"<% return [1] %>\")\n  def e3 = render(template: \"es/ret\", layout: false)\nend\n",
    "app/views/es/ret.html.erb" => "<% return 5 %>\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["e0 control plain", nil, "\"x\"", "EsController#e0"],
  ["e1 erb template with return", nil, "5", "EsController#e1"],
  ["e2 inline with return", nil, "[1]", "EsController#e2"],
  ["e3 erb template: with return", nil, "5", "EsController#e3"]
].freeze
