class PerformedTrialController < ActionController::Base
  attr_reader :seen
  before_action :lookup, only: :show
  before_action :later, only: :show
  def show
    @seen = @record
    head :ok
  end
  private
  def lookup
    @record = params[:mode]=="found" ? :record : nil
    return false if params[:mode]=="false_only"
    if @record.nil?
      render plain:"missing", status:404
      return false
    end
  end
  def later
    @record=nil if params[:overwrite]
  end
end
{"found"=>[:record,200],"missing"=>[nil,404],"false_only"=>[nil,200],"found&overwrite=yes"=>[nil,200]}.each do |mode,expected|
  request=ActionDispatch::Request.new(Rack::MockRequest.env_for("/?mode=#{mode}"))
  c=PerformedTrialController.new
  response=ActionDispatch::Response.new
  c.dispatch("show",request,response)
  actual=[c.seen,response.status]
  p [mode,actual,c.instance_variable_defined?(:@seen)]
  raise unless actual==expected && c.instance_variable_defined?(:@seen)==(response.status==200)
end
