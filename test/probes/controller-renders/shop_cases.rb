# Action View registers a handler for .ruby templates, whose compiled
# method returns the value of its last expression, so a render of such a
# template by name gives that value, not a String.
# The values are what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n",
    "app/controllers/qs_controller.rb" => "class QsController < ApplicationController\n  def r0 = render(plain: \"x\")\n  def r1 = render(\"r\", layout: false)\n  def r2 = render(template: \"qs/r\", layout: false)\n  def r3 = render(partial: \"p\")\n  def r4 = render(action: \"r\", layout: false)\nend\n",
    "app/views/qs/r.html.ruby" => "1 + 1\n",
    "app/views/qs/_p.html.ruby" => "[1, 2]\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["r0 control plain", nil, "\"x\"", "QsController#r0"],
  ["r1 ruby template by name", nil, "2", "QsController#r1"],
  ["r2 ruby template by template:", nil, "2", "QsController#r2"],
  ["r3 ruby partial", nil, "[1, 2]", "QsController#r3"],
  ["r4 ruby template by action:", nil, "2", "QsController#r4"]
].freeze
