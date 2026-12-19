require "action_controller"
require File.expand_path("app/controllers/paging_controller.rb")
c = PagingController.new
raise unless c.cached.nil?
begin
  c.offset
  raise "expected uninitialized arithmetic to fail"
rescue NoMethodError => e
  raise unless e.name == :-
end
[0,"5",nil].each do |page|
  c.params = ActionController::Parameters.new(page:)
  raise unless c.direct == c.after_reset && c.offset == (c.cached-1)*20
end
c.params = ActionController::Parameters.new(page:"-1")
begin
  c.after_reset
  raise "unexpected normal return"
rescue ArgumentError
  raise unless c.cached == -1
end
