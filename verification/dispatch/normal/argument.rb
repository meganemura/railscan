# Independent process. No post-boot action on the model before the call.
model = Tracking::Shipment
row = model.create!(number:SecureRandom.hex)
arg = row.number.dup
raise unless arg.instance_of?(String) && DeliveryStatus.delivered?(arg) == false
seen = []
arg.define_singleton_method(:respond_to?) do |*args|
  if seen.empty?
    model.after_find do |record|
      record.define_singleton_method(:delivered?) { :outside }
    end
  end
  seen << args.first
  super(*args)
end
raise unless arg.instance_of?(String) && DeliveryStatus.delivered?(arg) == :outside
raise unless DeliveryStatus.delivered?(row.number) == :outside
puts JSON.generate(argument_class:arg.class.name,first_hook:seen.first,affected:["this","next"],accepted:false)
