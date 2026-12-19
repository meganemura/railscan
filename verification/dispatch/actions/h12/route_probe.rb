require "action_controller"
set=ActionDispatch::Routing::RouteSet.new
set.draw do
  get "/s/:id/(:title)",to:"stories#show",as:"story_short_id"
end
host=Class.new
host.singleton_class.include(set.url_helpers)
host.define_singleton_method(:default_url_options){{host:"example.org"}}
path=host.method(:story_short_id_path)
url=host.method(:story_short_id_url)
raise unless path.call(1,title:"test")=="/s/1/test"
raise unless url.call(1,title:"test")=="http://example.org/s/1/test"
host.singleton_class.prepend(Module.new{def story_short_id_path(*) = 42})
raise unless host.story_short_id_path(1)==42 && host.method(:story_short_id_url)==url
p [host.method(:story_short_id_path)==path,host.method(:story_short_id_url)==url]
