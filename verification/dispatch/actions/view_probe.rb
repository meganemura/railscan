require "action_view"
require "action_view/helpers"
v=ActionView::Base.empty
strings=[v.tag.button{"x"},v.image_tag("/x.svg"),v.link_to("x","/"),v.button_to("x","/"),
  v.form_with(url:"/"),v.form_with(url:"/"){"x"},v.sanitize("x"),v.pluralize("2","word")]
p strings.map(&:class)
raise unless strings.all?(String) && v.sanitize(nil).nil?
