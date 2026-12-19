require "action_controller"
require "rack/mock"
require "json"
rows=JSON.parse(File.read("#{ARGV.fetch(0)}/route262.json"))["rows"]
count=Hash.new(0)
rows.each do |row|
  route=row.fetch("route")
  abort unless route && (route.last & %w[id story_id]).one?
  key=(route.last & %w[id story_id]).first
  ["id[]=7","id[]="].each do |q|
    req=ActionDispatch::Request.new(Rack::MockRequest.env_for("/?#{q}"))
    req.path_parameters={key.to_sym=>"abc"}
    params=ActionController::Parameters.new(req.parameters)
    case key
    when "id"
      raise unless params[:id]=="abc"
      count[:scalar]+=1
    when "story_id"
      raise unless params[:story_id]=="abc" && params[:id].is_a?(Array)
      count[:array]+=1
    end
  end
end
p count
