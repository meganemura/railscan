require "action_dispatch/testing/test_request"
outputs = %i[build make index forward twice empty other].product(%w[GET POST]).map do |name,verb|
  c = ExampleController.new
  c.set_request! ActionDispatch::TestRequest.create("REQUEST_METHOD"=>verb)
  c.set_response! ActionDispatch::Response.new
  result = c.public_send(name)
  case name
  when :empty then raise unless result.is_a?(ActiveRecord::QueryMethods::WhereChain)
  when :other then raise unless result.klass == Order
  else
    if verb == "GET"
      raise unless result == 302
    elsif [:build,:make].include?(name)
      raise unless result.is_a?(Coupon) && result.new_record?
    else
      raise unless result.klass == Coupon
    end
  end
  [name,verb,result.class.name]
end
puts outputs.inspect
