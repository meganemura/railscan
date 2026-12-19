require "action_controller"
class ClockHost < ActionController::Base
  def run_callbacks_only
    run_callbacks(:process_action){ :body }
  end
  def stamp
    @events<<:original
  end
  def events
    @events=[]
    set_response!(ActionDispatch::Response.new)
    run_callbacks_only
    @events
  end
end
registered=ClockHost.before_action(:stamp)
raise unless registered==[:stamp]
raise unless ClockHost.new.events==[:original]
class DerivedClockHost < ClockHost
  private
  def stamp
    @events<<:override
  end
end
raise unless DerivedClockHost.new.events==[:override]
raise unless DerivedClockHost.skip_before_action(:stamp)==[:stamp]
raise unless DerivedClockHost.new.events==[] && ClockHost.new.events==[:original]
extra=proc{}
raise unless ClockHost.before_action(:stamp,&extra)==[:stamp,extra]
raise unless ClockHost.before_action(:stamp,:other,only: :index)==[:stamp,:other]
puts "registration result, private override, skip, block and options checked"
