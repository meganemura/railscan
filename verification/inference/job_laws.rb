# frozen_string_literal: true
require_relative "job_rounds"
boot = {"jobs"=>{"::Shipment"=>{"parameter"=>"row"}}, "models"=>%w[::Order ::Customer]}
solver = EnqueueFlow.new(boot)
call = Sigfactory::Parameters::Call.new(path:"app/sender.rb",line:2,name:"perform_later",
  kind:"typed",receiver:"const",receiver_type:"singleton(::Shipment)",
  reached:["::ActiveJob::Enqueuing::ClassMethods#perform_later"],arguments:[["send","::Order"]],keywords:{},spread:nil)
other = call.with(arguments:[["send","::Customer"]])
raise unless solver.decide([]).empty?
raise unless solver.decide([call]).map(&:type) == ["::Order"]
[call,other].permutation.each { |args| raise unless solver.decide(args).map(&:type) == ["::Customer | ::Order"] }
[call.with(arguments:[["send","untyped"]]),call.with(spread:"splat"),call.with(kind:"unknown"),
 call.with(reached:["::Custom.perform_later"]),call.with(receiver_type:nil),call.with(name:"perform_now"),
 call.with(arguments:[["send","::Order?"]]),call.with(arguments:[]),call.with(keywords:{"x"=>"::String"})].each do |bad|
  [call,bad].permutation.each { |args| raise unless solver.decide(args).empty? }
  raise unless solver.decide([call]).map(&:type) == ["::Order"]
end
puts solver.rounds.size
