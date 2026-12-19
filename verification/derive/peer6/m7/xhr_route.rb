require_relative "xhr_snapshot"
require "rack/mock"
dir=ARGV.fetch(0)
lib=Gem.loaded_specs.fetch("actionpack").full_gem_path+"/lib"
pin(lib+"/action_dispatch/routing/route_set.rb","4cd8c9907271fb32da121b4f61c21b9c0d4efe74f436d21ff641b34024b590b0")
pin(lib+"/action_controller/metal.rb","c8559e0a0c9e40ac9a29a4ae01de7c9aab7c438e1af751368e10e3802024cb36")
root="verification/targets/lobsters"
raw=pin(root+"/config/routes.rb","da7be26acc34560cfaa7b6d25092b67731d0ab26be22e0be0616df076b9b441a")
# Exact subset, no loading of application constants or route code.
raise unless raw.lines[130].strip=="resources :comments, except: [:index, :new, :destroy] do" &&
  raw.lines[131].strip=="member do" && raw.lines[263].strip=="namespace :mod do" &&
  raw.lines[276].strip=="resources :comments, only: [:destroy]" &&
  raw.include?('post "/stories/preview" => "stories#preview"')
members=raw.lines[132..140].filter_map{|l|m=/^\s+(get|post) "(\w+)"$/.match(l);m && [m[1],m[2]]}
raise unless members.size==7
routes=ActionDispatch::Routing::RouteSet.new
routes.draw do
  resources :comments, except: [:index,:new,:destroy] do
    member do
      members.each{|verb,name|public_send(verb,name)}
    end
  end
  namespace :mod do
    resources :comments, only: [:destroy]
  end
  post "/stories/preview" => "stories#preview"
end
entries=routes.routes.map do |r|
  [r.defaults.fetch(:controller).camelize+"Controller",r.defaults.fetch(:action)]
end.uniq
data=JSON.load_file("#{dir}/xhr.json")
target="render_created_comment"
paths=[]
tree=Prism.parse_file(root+"/app/controllers/comments_controller.rb")
walk(tree.value) do |n,o,m|
  next unless Prism::CallNode===n && n.name.to_s==target
  raise unless !n.receiver && entries.include?([o,m])
  paths<<[o,m,n.location.start_line]
end
raise unless paths.map(&:last)==[43,58,225]
rows=data.fetch("sites").flat_map do |s|
  owner,method=s.values_at("owner","method")
  direct=entries.include?([owner,method])
  via=direct ? [[owner,method,0]] : paths.select{|o,_,_|o==owner && method==target}
  raise if via.empty?
  via.map{|o,m,line|{owner:o,action:m,helperLine:line,site:s.fetch("offset"),method:}}
end
p rows.size
File.write("#{dir}/routes_xhr.json",JSON.generate({entries:,rows:}))

class XhrProbeController < ActionController::Metal
  def index
    self.response_body=inner
  end
  def change
    self.request=Class.new(ActionDispatch::Request){def xhr?; "not bool";end}.new(request.env)
    self.response_body=inner
  end
  private
  def inner
    [request.class.equal?(ActionDispatch::Request),request.xhr?].join(":")
  end
end
probe=ActionDispatch::Routing::RouteSet.new
probe.draw do
  get "/probe",to:"xhr_probe#index"
  get "/change",to:"xhr_probe#change"
end
http=Rack::MockRequest.new(probe)
raise unless http.get("/probe").body=="true:false" &&
  http.get("/probe","HTTP_X_REQUESTED_WITH"=>"XMLHttpRequest").body=="true:true" &&
  http.get("/change").body=="false:not bool"
