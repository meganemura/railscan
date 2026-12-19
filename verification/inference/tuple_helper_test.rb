# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
positions = JSON.parse(File.read(file)).fetch("positions")
key = ["::PaletteController",:return,:caption]
run = ->(p) { flow.controller_fields(p).first[key] }
raise unless run.call(positions) == "(::String)?"
raise if run.call([])
target = flow.rows.find { _1[:key] == ["::HolidayHelper",:singleton,:logo] }
orig = target[:types]
["untyped","::String | nil","::Symbol | ::String","::Money | nil"].each do |ty|
  target[:types] = [ty]
  raise if run.call(positions)
end
target[:types] = orig
raise unless run.call(positions) == "(::String)?"
