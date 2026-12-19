require "action_controller"
require "rack/mock"
class AssignmentProbe < ActionController::Base
  def recipient_username=(value)
    :ignored
  end

  def index
    params[:to]=Object.new if params[:inject]
    result=respond_to do |format|
      format.html do
        if params[:to]
          self.recipient_username=params[:to]
        end
      end
      format.json { render json: [] }
    end
    response.set_header("X-Class",result.class.name)
    head :ok unless performed?
  end
end
request=Rack::MockRequest.new(AssignmentProbe.action(:index))
{"?"=>"NilClass","?to=x"=>"String","?to[]=x"=>"Array","?to[k]=x"=>"ActionController::Parameters","?inject=x"=>"Object"}.each do |query,expected|
  response=request.get("/"+query,"HTTP_ACCEPT"=>"text/html")
  raise [query,response.status,response["X-Class"]].inspect unless response["X-Class"]==expected
end
p request.get("/","HTTP_ACCEPT"=>"application/json")["X-Class"]
