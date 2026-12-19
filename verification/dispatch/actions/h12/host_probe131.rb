require "action_controller"
require "action_view"
require "json"
view = ActionView::Base.empty
controller = ActionController::Base.new
facts = %i[content_tag link_to image_tag pluralize raw class_names number_to_human render].map do |name|
  owners = [view,controller].map do |host|
    next unless host.respond_to?(name,true)
    m = host.method(name)
    {owner:m.owner.name,original:m.original_name,public:host.respond_to?(name)}
  end
  raise if owners[0].nil? || owners[0]==owners[1]
  [name,owners]
end
raise unless view.content_tag(:span,"x").is_a?(String)
shadow = Module.new { def content_tag(*) = :other }
view.singleton_class.prepend(shadow)
raise unless view.content_tag(:span,"x")==:other
puts JSON.pretty_generate(facts.to_h)
