require "action_controller"
def merged(input)
  params = ActionController::Parameters.new(leaf: input)
  { title: "default" }.merge(params.fetch(:leaf, {}).permit(:title))
end
[nil, true, false, 1, "s", [], {}].each do |value|
  h = merged({title:value})
  raise unless h.instance_of?(Hash) && h[:title] == "default"
  raise unless (value.is_a?(Array) || value.is_a?(Hash)) ? !h.key?("title") : h["title"] == value
end
begin
  merged(["title"])
  raise
rescue NoMethodError => error
  raise unless error.name == :permit
end
# A broader caller can inject a permitted scalar outside the request domain.
raise unless merged({title:Time.now})["title"].is_a?(Time)
