require "action_controller"
P=ActionController::Parameters
def filter(value)
  P.new(item:value).require(:item).permit(:title)
end
[false,123,"x",["x"]].each do |x|
  begin
    filter(x)
    raise "unexpected return"
  rescue NoMethodError => e
    raise unless e.name==:permit
  end
end
p=filter({title:"x"})
raise unless [p,p.except(:title),p.merge(other:1)].all?{|x|P===x && x.permitted?}
class OtherValue
  def permit(*) = 42
end
raise unless filter(OtherValue.new)==42
puts "4 non-returns, permitted copies and alternate dispatch checked"
