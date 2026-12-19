require "active_record"
require "json"
require "digest"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples){|t|t.string :replacement; t.string :selector}
class Sample < ActiveRecord::Base
  def selector=(s)
    s=s.strip
    super
  end
end
r=Sample.new
results=[nil,false,true,42,1.5,"x"].map do |v|
  raise unless r.public_send(:replacement=,v).equal?(v)
  [v,r.replacement]
end
raise unless r.public_send(:selector=," a ")=="a" && (r.selector=" b ")==" b " && r.selector=="b"
m=r.method(:replacement=)
raise unless m.owner==Sample.const_get(:GeneratedAttributeMethods)
require_relative "writer_guard"
guard=WriterGuard.new(Sample,:replacement)
raise unless guard.status(r)==:active
other=Sample.new
other.define_singleton_method(:replacement=){|v| :alternate}
raise unless guard.status(other)==:singleton && guard.status(r)==:active
Sample.define_method(:unrelated){42}
raise unless guard.status(r)==:active
generated=Sample.const_get(:GeneratedAttributeMethods,false)
original=generated.instance_method(:replacement=)
generated.define_method(:replacement=){|v| :same_owner}
raise unless guard.status(r)==:lookup
generated.define_method(:replacement=,original)
raise unless guard.status(r)==:active
initial=guard.status(r)
module AlternateWriter
  def replacement=(v)
    super
    :alternate
  end
end
Sample.prepend(AlternateWriter)
raise unless guard.status(r)==:lookup
raise unless r.public_send(:replacement=,42)==:alternate && (r.replacement=42)==42
puts JSON.generate({guard:ENV["OVERRIDE"] ? guard.status(r) : initial,version:ActiveRecord.version.to_s,results:,pin:Digest::SHA256.file(ActiveModel::AttributeSet.instance_method(:write_from_user).source_location.first).hexdigest})
