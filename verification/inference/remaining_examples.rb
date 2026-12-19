# frozen_string_literal: true
require "json"
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
links = JSON.parse(File.read(ARGV.first)).fetch("links")
raise unless ColumnExport.new.first.nil?
c = Customer.create!(name:"Ada")
Order.create!(customer:c,total:Money.new(42))
observations = links.group_by { _1["source"]["key"] }.map do |(owner,_,name),sites|
  subject = Object.const_get(owner).new
  m = subject.method(name)
  calls = []
  trace = TracePoint.new(:c_call,:call) do |point|
    next unless sites.any? { _1["id"].last == point.method_id.to_s }
    frames = [[point.path,point.lineno]]
    frames << caller_locations(1,2).last.then { [_1.path,_1.lineno] } if point.event == :call
    next unless frames.any? { |path,line| path.end_with?(sites.first["source"]["path"]) && line == sites.first["source"]["site"].first }
    calls << ["::#{point.defined_class.name}",point.method_id.to_s]
  end
  result = trace.enable { m.call(*Array.new(m.arity) { Object.new }) }
  expected = sites.map { [_1["owner"],_1["id"].last] }
  {owner:,name:,expected:,observed:calls.select { expected.include?(_1) },result:result.class.name}
end
File.write(ARGV[1],JSON.pretty_generate(observations))
p observations.map { [_1[:name],_1[:observed].size,_1[:expected].size,_1[:result]] }
raise unless observations.all? { _1[:expected] == _1[:observed] }
