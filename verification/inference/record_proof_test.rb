# frozen_string_literal: true
require_relative "delivery_state"
require_relative "record_tail"
root,file = ARGV
rows = DeliveryState.new(root,controllers:true).rows
sites = JSON.parse(File.read(file)).fetch("positions")
solve = lambda do |p|
  seeds = RecordSlice.solve(root,rows,p)
  RecordTail.close(rows,seeds).first
end
owner = "::NoticeFields"
expected = [:rank,:first,:second].to_h { [[owner,:return,_1],"::Integer | nil"] }
caption = [owner,:return,:caption]
expected[caption] = "::String"
raise unless solve.call(sites) == expected
rank = sites.find { _1.first.last == "rank" && _1.first.first.end_with?("notice_fields.rb") }
raise unless solve.call(sites - [rank]) == {caption=>"::String"}
raise unless solve.call(sites + [rank]) == {caption=>"::String"}
raise unless solve.call(sites - [rank] + [[rank.first,"typed",["::Other#rank"],"untyped"]]) == {caption=>"::String"}
raise unless solve.call([]).empty?
first = rows.find { _1[:key] == [owner,:instance,:first] }
orig = first[:node]
source = File.read(File.join(root,first[:path]))
source = source.sub('caption(user: input, text: "first #{input}")','return false if input')
first[:node] = Prism.parse(source).value.breadth_first_search { Prism::DefNode === _1 && _1.name == :first }
raise if solve.call(sites).key?([owner,:return,:first])
first[:node] = orig
