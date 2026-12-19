# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
rows = flow.rows
defs = rows.select { _1[:key].first == "::Annotation" }.to_h { [_1[:key].last,_1] }
expected = defs.key?(:fill) ? %i[fill fill_optional] : []
data = JSON.parse(File.read(file))
state = {}
%i[annotate maybe].each do |id|
  type = data["state"].to_h[["::Annotation","return",id.to_s]]
  raise unless type
  state[["::Annotation",:return,id]] = type
end
values,origins = WriteBound.solve(rows,state)
raise values.inspect unless values.keys.map(&:last).sort == expected
if ENV["WRITE_BOUND"] == "after"
  saved = data.fetch("evidence").find { _1["group"] == "write_bound" }
  raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,origins]))
  dir = File.join(File.dirname(file),"sig")
  index = Inventory.index(dir)
  values.each do |(owner,_,name),(contract,nullable,attrs)|
    method = index.fetch([owner,:instance,name]).first.last.overloads.first.method_type
    raise unless method.type_params.first.upper_bound.to_s == contract
    raise unless method.type.return_type.to_s == (nullable ? "Input?" : "Input")
    raise unless method.type.required_positionals.first.type.to_s == method.type.return_type.to_s
    raise unless attrs == ["note"]
  end
end
row = defs.fetch(:annotate)
["item.note ||= @input","item.note ||= 'ok'; item = nil","return nil if @skip; item.note ||= 'ok'",
 "item.note ||= 'ok'; return true if @skip","item.note ||= 'ok'; item.save!"].each do |body|
  node = Prism.parse("def annotate(item); #{body}; item; end").value.statements.body.first
  raise body unless WriteBound.solve([row.merge(node:node)],{}).first.empty?
end
