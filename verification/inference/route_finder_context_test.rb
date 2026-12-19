# frozen_string_literal: true
require_relative "route_finder_context"
require "action_dispatch"
require "action_controller"
src = <<~CODE
  Rails.application.routes.draw do
    resources :books do
      namespace :notes do
        resources :items
      end
    end
    get "/:id/:slug", to: "books#show"
    get "/optional(/:id)", to: "books#show"
    resources :users, param: :slug
  end
CODE
s = RouteFinderContext.segments(src)
raise unless RouteFinderContext.scalar?(s[4],"create","book_id")
raise if RouteFinderContext.scalar?(s[4],"create","id")
raise unless RouteFinderContext.scalar?(s[4],"show","id")
raise if RouteFinderContext.scalar?(s[2],"index","id")
raise unless RouteFinderContext.scalar?(s[7],"show","id")
raise if s[8] || s[9]
routes = ActionDispatch::Routing::RouteSet.new
routes.draw do
  get "/items/:id", to: ->(env) { [200,{},[ActionDispatch::Request.new(env).parameters[:id].inspect]] }
  get "/items", to: ->(env) { [200,{},[ActionDispatch::Request.new(env).parameters[:id].inspect]] }
end
client = Rack::MockRequest.new(routes)
raise unless client.get("/items/7?id[]=1").body == '"7"'
raise unless client.get("/items?id[]=1").body == '["1"]'
puts ActionPack::VERSION::STRING
