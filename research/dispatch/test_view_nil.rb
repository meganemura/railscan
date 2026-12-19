require "action_controller"
require "action_view"
# Synthetic normal entry. Test view assignment, not the app or route availability.
class DispatchEntryController < ActionController::Base
  def new
    @generic = Object.new
  end
  def edit
    instance_variable_set("@specific", Object.new)
  end
end
class DispatchEntryView < ActionView::Base
  def input
    @specific
  end
end
[:new,:edit].each do |action|
  controller=DispatchEntryController.new
  controller.public_send(action)
  view=DispatchEntryView.with_empty_template_cache.new(ActionView::LookupContext.new([]),controller.view_assigns,controller)
  raise unless view.input.nil? == (action == :new)
  p [action,controller.view_assigns.keys,view.input.class]
end
