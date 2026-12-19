require "action_controller"
require "date"
values=[1,1.25,"x",true,false,nil,["x"],{k:"x"},Date.today]
classes=values.map do |v|
  input=ActionController::Parameters.new(record:{reason:v})
  first=input.require(:record).permit(:reason)
  second=input.require(:record).permit(:reason)
  raise if first.equal?(second)
  before=first[:reason]
  first[:reason]=Object.new
  raise unless first[:reason].class==Object && second[:reason]==before
  before.class
end
raise unless classes==[Integer,Float,String,TrueClass,FalseClass,NilClass,NilClass,NilClass,Date]
p classes
