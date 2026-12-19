# frozen_string_literal: true
require_relative "delivery_state"
root,report = ARGV
flow = DeliveryState.new(root,controllers:true)
owner = "::ShippingQuote"
state = {[owner,:default_keyword,:express]=>"false"}
field = [owner,:ivar,:@express]
expected = {field=>"(false)?"}
spaces = flow.facts["namespaces"].group_by { _1["name"] }
solve = ->(path,input=state) { DefaultStorage.solve(path,flow.rows,spaces,Hash.new([]),input).first }
raise unless solve.call(root) == expected && solve.call(root,{}).empty?
raise unless JSON.parse(File.read(report))["state"].include?([[owner,"ivar","@express"],"(false)?"])
Dir.mktmpdir do |dir|
  FileUtils.cp_r(File.join(root,"app"),dir)
  file = File.join(dir,"app","other.rb")
  ["@express = true","@express ||= 1","@express, y = pair","attr_accessor :express","instance_variable_set(key, 2)"].each do |code|
    File.write(file,"module LateWriter; #{code}; end")
    raise code unless solve.call(dir).empty?
  end
  File.write(file,"@other = 3")
  raise unless solve.call(dir) == expected
end
