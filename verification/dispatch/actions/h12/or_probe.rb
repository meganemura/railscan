require "action_controller"
def read(params)
  params[:story_id] || (return [:rhs,params[:id]])
  [:lhs,params[:story_id]]
end
a=ActionController::Parameters.new(story_id:"",id:["7"])
raise unless read(a)==[:lhs,""]
b=ActionController::Parameters.new(id:"7")
raise unless read(b)==[:rhs,"7"]
a[:story_id]=false
raise unless read(a)==[:rhs,["7"]]
b[:story_id]=["8"]
raise unless read(b)==[:lhs,["8"]]
puts "mutation breaks RHS, query injection breaks union narrowing"
