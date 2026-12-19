# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
data = JSON.parse(File.read(file))
state = data["state"].to_h
fields = state.filter_map do |(owner,k,name),t|
  [[owner,k.to_sym,name.to_sym],t] if k == "ivar" && owner == "::DiscountNotice"
end.to_h
def projected(flow,fields,data)
  flow.readers(fields,data["positions"],[]).first.select { |k,_| k[1] == :reader }
end
expected = state.select { |(_,k,_),_| k == "reader" }
actual = projected(flow,fields,data)
raise unless JSON.parse(actual.to_a.to_json).to_h == expected && !actual.empty?
raise unless projected(flow,{},data).empty?
cut = data.merge("positions"=>data["positions"].reject { _1.first.last == "attr_reader" })
raise unless projected(flow,fields,cut).empty?
