require "action_controller"
class PrefixProbe < ActionController::Base
  before_action(if: -> { @mode != :skip }) do
    self.response_body="done" if @mode==:stop
    raise ArgumentError if @mode==:raise
  end
  before_action :write_value
  around_action :wrapper
  def exercise(mode)
    set_response!(ActionDispatch::Response.new)
    @mode=mode
    @events=[]
    run_callbacks(:process_action){ @events<<[:body,@value] }
    @events
  rescue ArgumentError
    @events<<:rescued
  end
  private
  def write_value
    @events<<:write
    @value=7
  end
  def wrapper
    @value="replaced" if @mode==:replace
    yield unless @mode==:no_yield
  end
end
{normal:[:write,[:body,7]],skip:[:write,[:body,7]],stop:[],raise:[:rescued],
 replace:[:write,[:body,"replaced"]],no_yield:[:write]}.each do |mode,want|
  actual=PrefixProbe.new.exercise(mode)
  raise [mode,actual].inspect unless actual==want
end
puts "six prefix paths checked"
