require "action_controller"
require "action_controller/caching/pages"
class ExampleController < ActionController::Base
  include ActionController::Caching::Pages
  def self.caches_page(*actions)
    super(*actions, if: proc { true })
  end
end
class SubController < ExampleController
end
[ExampleController,SubController].each do |host|
  method=host.method(:caches_page)
  raise unless method.super_method.owner==ActionController::Caching::Pages::ClassMethods
  host.perform_caching=false
  raise unless host.caches_page(:show).nil?
  host.perform_caching=true
  result=host.caches_page(:show, if: -> { true })
  raise unless Array===result && result.one? && Proc===result.first
end
module AlterRegistration
  def after_action(*) = false
end
SubController.singleton_class.prepend(AlterRegistration)
raise unless SubController.method(:caches_page).super_method.owner==ActionController::Caching::Pages::ClassMethods
raise unless SubController.caches_page(:show)==false
puts "two hosts off/on; unchanged super with altered nested dispatch"
