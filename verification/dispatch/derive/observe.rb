# Disposable positive replay. These observations do not establish completeness.
Rails.application.eager_load!
begin
  DispatchProbe.direct
  raise "expected miss"
rescue ActiveRecord::RecordNotFound
end
raise unless DispatchProbe.absent.nil? && DispatchProbe.optional(false).nil?
%w[fixed first second].each { Tracking::Shipment.create!(number:_1) }
outcomes = lambda do
  [DispatchProbe.direct,DispatchProbe.absent,DispatchProbe.optional(true),DispatchProbe.choose(true),
    DispatchProbe.choose(false),DispatchProbe.rebound(Object.new),DispatchProbe.ignored]
end
raise unless outcomes.call == [false]*7
Tracking::Shipment.find_each { _1.scans.create!(place:"door") }
raise unless outcomes.call == [true]*7
raise unless DispatchProbe.optional(false).nil?
puts "fixture observations passed"
