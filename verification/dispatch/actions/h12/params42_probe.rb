require "action_controller"
require_relative "params42"
klass = ActionController::Parameters
[{}, {item: []}, {item: "s"}, {item: [{name:"abc"}]}, {item: {name:"abc"}}].each do |data|
  params = klass.new(data)
  begin
    value = params.expect(item: [:name])
    raise unless value.is_a?(klass) && value.permitted?
  rescue ActionController::ParameterMissing
    raise if data[:item].is_a?(Hash)
  end
end
array = klass.new(item: [{name:"a"}]).expect(item: [[:name]])
raise unless array.is_a?(Array)
["params.expect(item: [])", "params.expect(item: [[:name]])", "params.expect(:item)",
 "params.expect(item: [:name], user: [:id])", "params.require(:item)&.permit(:name).merge(user: @user.id)"].each do |src|
  raise src if contract(Prism.parse(src).value.statements.body.first)
end
initial = klass.new(item: {name: "a", extra: "b"}).require(:item)
allowed = initial.permit(:name)
raise unless !initial.permitted? && allowed.permitted? && allowed.merge(id: 1).permitted?
raise if initial.merge(id: 1).permitted?
