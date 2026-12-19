require "json"
require "open3"

# Definition ids only have meaning within this process and snapshot.
module Provider
  def value = "ok"
end
reference = Provider.instance_method(:value)
classes = Array.new(6){Class.new { include Provider }}
classes[2].prepend(Module.new { def value = 0 })
classes[3].class_eval { private :value }
classes[4].class_eval { undef_method :value }
classes[5].class_eval { def value = false }
def observe(klass,host,reference)
  visible = Module.instance_method(:public_method_defined?).bind_call(klass,:value)
  effective = begin
    m = Module.instance_method(:instance_method).bind_call(klass,:value)
    m.owner.equal?(reference.owner) && m==reference ? 1 : 2
  rescue NameError
    nil
  end
  {host:,effective:,publicLookup:visible}
end
first = observe(classes.first,0,reference)
cases = classes.drop(1).map do |klass|
  {hosts:[0,1],rows:[first,observe(klass,1,reference)],expected:1}
end
good = cases.first
cases << good.merge(rows:[first])
cases << good.merge(rows:[first,first])
cases << good.merge(rows:good[:rows].reverse)
cases << good.merge(hosts:[0,0],rows:[first,first])
cases << good.merge(hosts:[],rows:[])
cases << good.merge(expected:2)
cases << good.merge(expected:2,rows:good[:rows].map{|r|r.merge(effective:2)})
# Re-evaluate the same definition site with a different captured value.
factory = ->(x){Provider.define_method(:value){x}}
factory.call("before")
old = Provider.instance_method(:value)
factory.call(7)
current = classes.first.instance_method(:value)
raise unless old.owner==current.owner && old.source_location==current.source_location &&
  old.bind_call(classes.first.new)=="before" && classes.first.new.value==7
cases << good.merge(rows:[first,observe(classes[1],1,old)])
file = ARGV.fetch(0)
File.write(file,JSON.generate(cases))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/HostEvidence.lean",file)
puts log
raise unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*(cases.size-1)
