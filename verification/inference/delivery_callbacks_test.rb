# frozen_string_literal: true
require_relative "delivery_callbacks"
require "tmpdir"
Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/app")
  src = <<~RUBY
    class ConvertJob < ActiveJob::Base
      around_perform do |job, run|
        arg = job.arguments[0]
        record = if arg.is_a?(Integer)
          Order.find(arg)
        else
          arg
        end
        job.arguments[0] = record
        run.call
      end
    end
  RUBY
  parse = lambda do |code|
    File.write("#{root}/app/job.rb",code)
    DeliveryCallbacks.new(root).identify(%w[ConvertJob ActiveJob::Base])
  end
  rule = parse.call(src)
  raise unless rule[:model] == "::Order"
  [src.sub("run.call","run.call; run.call"),src.sub("Order.find","Order.find_by"),
   src.sub(" = record"," = arg"),src.sub("run.call","job.arguments.clear; run.call"),
   src.sub("around_perform","before_perform"),src.sub("Integer","String")].each do |code|
    raise unless parse.call(code)[:blocked]
  end
  [["::Integer | ::Order","::Order"],["::Integer | ::String","::Order | ::String"],
   ["::String","::String"],[nil,nil]].each do |input,expected|
    raise unless DeliveryCallbacks.apply(rule,[input,"bool"],["::Order"]) == [expected,"bool"]
  end
end
