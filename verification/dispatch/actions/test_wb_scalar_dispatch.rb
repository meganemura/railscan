require "action_controller"
require "json"

# Synthetic request only. Probe retained keys as well as their value classes.
def project(value, filter)
  input = ActionController::Parameters.new(title: value)
  {title: "fallback"}.merge(input.permit(filter).to_h)
end

rows = ["s", 1, 2.0, false, true, nil, ["s"], {inner: "s"}]
JSON.parse(JSON.generate(rows)).each_with_index do |v,i|
  h = project(v, :title)
  raise unless h.instance_of?(Hash) && h.fetch(:title) == "fallback"
  if i < 6
    raise unless h.key?("title") && h.fetch("title").eql?(v)
  else
    raise if h.key?("title")
  end
end
raise unless project(["s"], title: []).fetch("title").is_a?(Array)
raise unless project({inner: "s"}, title: [:inner]).fetch("title").is_a?(Hash)
require "date"
raise unless project(Date.today, :title).fetch("title").is_a?(Date)
puts "actionpack #{Gem.loaded_specs.fetch("actionpack").version} scalar=6 dropped=2 changed_filter=2 outside_domain=1"
