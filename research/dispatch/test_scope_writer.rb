require "active_record"
require "action_controller"
class ScopeExample < ActiveRecord::Base
end
raise unless ScopeExample.scope(:with_body,-> { all })==:with_body
raise unless ScopeExample.scope(:with_body,-> { all }).nil?
class WriterExample
  def content=(value)
    @stored=value.to_s
  end
  def body=(value)
    self.content=value
  end
end
value=ActionController::Parameters.new(body:42).permit(:body)[:body]
raise unless value==42 && WriterExample.new.public_send(:body=,value)==42
raise if ActionController::Parameters.new(body:[42]).permit(:body).key?(:body)
puts "symbol then nil; numeric retained; array filtered"
