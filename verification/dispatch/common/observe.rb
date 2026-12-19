# Local fixtures only. No subscriber or external message transport.
require "timeout"
class LocalStream
  attr_reader :received
  def initialize = @received = Queue.new
  def subscribe(*args) = @received << args.first
end
bus = LocalStream.new
server = Struct.new(:event_loop,:pubsub).new(ActionCable::Connection::StreamEventLoop.new,bus)
conn = Struct.new(:server,:identifiers,:current_customer,:pubsub).new(server,[:current_customer],"sample",bus)
begin
  channel = OrderChannel.new(conn,"sample")
  pool = channel.subscribed
  raise unless pool.instance_of?(Concurrent::ThreadPoolExecutor)
  Timeout.timeout(3) { bus.received.pop }
  channel.instance_variable_set(:@unsubscribed,true)
  raise unless channel.subscribed.nil?
ensure
  server.event_loop.stop
  pool.shutdown if pool.is_a?(Concurrent::ThreadPoolExecutor)
end
[
  [Money,[40],{},40],[TypedId,[40],{},40],[Checkout,[Customer.new],{},:first],
  [ReceiptLink,["x"],{},"x"],[Restock,[Coupon.new],{},:first],
  [Payments::CardCharge,[Order.new],{},:first],
  [ShippingQuote,[Parcel.new(weight:1)],{},false],
  [ShippingQuote,[Parcel.new(weight:1)],{express:true},true],
  [TypedId::Type,[TypedId],{},nil],[Parcel,[],{weight:1},nil]
].each do |owner,args,kw,expected|
  value = owner.allocate.send(:initialize,*args,**kw)
  raise owner.name unless value.equal?(expected == :first ? args.first : expected) || value == expected
  raise unless owner.new(*args,**kw).instance_of?(owner)
end
puts "active/closed exits, ten initializer calls and construction controls passed"
