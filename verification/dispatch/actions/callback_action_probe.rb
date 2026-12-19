require "action_controller"
class ActionProbe < ActionController::Base
  self.raise_on_missing_callback_actions=false
  before_action :switch
  before_action :late, only: :second
  def first; end
  def second; end
  def exercise(mode)
    set_response!(ActionDispatch::Response.new)
    self.action_name="first"
    @mode=mode
    @trace=[]
    run_callbacks(:process_action){ @trace<<:body }
    @trace
  end
  private
  def switch
    @trace<<:switch
    case @mode
    when :mutate then self.action_name="second"
    when :halt then self.response_body="finished"
    end
  end
  def late
    @trace<<:late
  end
end
raise unless ActionProbe.new.exercise(:normal)==[:switch,:body]
raise unless ActionProbe.new.exercise(:mutate)==[:switch,:late,:body]
raise unless ActionProbe.new.exercise(:halt)==[:switch]
puts "action mutation and performed response checked"
