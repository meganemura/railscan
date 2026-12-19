# Run only in the isolated shop fixture.
require "digest"
require "json"
rows = [Coupon,Order].product([:new,:where]).map do |klass,selector|
  m = klass.method(selector)
  file,line = m.source_location
  obj = selector == :new ? klass.new : klass.where(id:1)
  raise unless selector == :new ? obj.new_record? : obj.klass.equal?(klass)
  signature = Digest::SHA256.file("sig/sigfactory/#{klass.name.downcase}.rbs").hexdigest
  {signature:,expected_receiver:klass.name,receiver:m.receiver.name, selector:, owner:m.owner.name, file:, line:,
    sha:Digest::SHA256.file(file).hexdigest, observed:obj.class.name,
    empty_where:klass.where.class.name}
end
File.write(ENV.fetch("LEDGER"),JSON.pretty_generate(rows))
