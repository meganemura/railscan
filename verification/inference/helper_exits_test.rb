require_relative "helper_exits"
require "action_controller"

def boolean_exit(expr)
  tree = Prism.parse(expr)
  raise unless tree.success?
  HelperExits.present?(tree.value.statements.body.first)
end
raise unless boolean_exit("Current.person.present? && token.present?")
raise if boolean_exit("token&.present?") || boolean_exit("token.present? && other")
raise if boolean_exit("token.present? { break 1 }")

class PredicateHost < ActionController::Base
  helper_method :active?
  private
  def active? = false
end
class OtherHost < PredicateHost
  def active? = 1
end
def delegate(host)
  view = Object.new.extend(host._helpers)
  view.define_singleton_method(:controller) { host.new }
  view.active?
end
raise unless delegate(PredicateHost) == false && delegate(OtherHost) == 1
puts "helper exits OK"
spaces = [{"name"=>"Mid","superclass"=>"Base","defined_methods"=>[]},
  {"name"=>"Leaf","superclass"=>"Mid","defined_methods"=>[{"name"=>"active?","singleton"=>false}]}]
raise unless HelperExits.overridden?(spaces,"Base","active?")
raise if HelperExits.overridden?(spaces,"Base","other?")
