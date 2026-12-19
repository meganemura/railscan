require "action_dispatch/testing/test_request"
class ParameterProbeController < ActionController::Base
  def payload
    params.require(:story).permit(:title, tags: [])
  end

  def page
    p = params[:page].to_i
    if p == 0
      p = 1
    elsif p < 0 || p > (2**32)
      raise ActionController::RoutingError.new("page out of bounds")
    end
    p
  end
end
c = ParameterProbeController.new
P = ActionController::Parameters
[["0",1],["8",8],[nil,1],["-1",ActionController::RoutingError],
 ["4294967297",ActionController::RoutingError],[["1"],NoMethodError]].each do |input,want|
  c.params = P.new(page:input)
  got = begin
    c.page
  rescue ActionController::RoutingError,NoMethodError => e
    e.class
  end
  raise unless got == want
end
[{title:"text"},nil,"bad",false,["item"]].each do |input|
  c.params = P.new(story:input)
  begin
    filtered = c.payload
    raise unless Hash === input && P === filtered && P === filtered.except(:title) &&
      P === filtered.merge(editor_id:1) && filtered.blank? == false
  rescue ActionController::ParameterMissing,NoMethodError
    raise if Hash === input
  end
  begin
    expected = c.params.expect(story:[:title])
    raise unless Hash === input && P === expected
  rescue ActionController::ParameterMissing
    raise if Hash === input
  end
end
puts "6 numeric, 5 require/permit, 5 expect"
