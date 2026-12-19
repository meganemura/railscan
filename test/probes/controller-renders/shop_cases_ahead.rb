# Code the app runs after the boot that puts a render ahead of Action
# Pack's in a controller: an initializer, a load hook, a concern's included
# block, a constant found by name.
# The values are what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n",
    "app/models/odd_render.rb" => "module OddRender\n  def render(*, **) = :odd\nend\n",
    "app/controllers/concerns/odd_concern.rb" => "module OddConcern\n  extend ActiveSupport::Concern\n  included do\n    define_method(:render) { |*, **| :odd }\n  end\nend\n",
    "config/initializers/odd_render.rb" => "Rails.application.config.to_prepare do\n  C1Controller.prepend(OddRender)\nend\n",
    "app/controllers/c1_controller.rb" => "class C1Controller < ApplicationController\n  def r = render(plain: \"x\")\nend\n",
    "app/controllers/c3_controller.rb" => "class C3Controller < ApplicationController\n  include OddConcern\n  def r = render(plain: \"x\")\nend\n",
    "app/controllers/c0_controller.rb" => "class C0Controller < ApplicationController\n  def r = render(plain: \"x\")\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["c0 control", nil, "\"x\"", "C0Controller#r"],
  ["c1 to_prepare prepend", nil, ":odd", "C1Controller#r"],
  ["c3 concern included block define_method", nil, ":odd", "C3Controller#r"],
].freeze
