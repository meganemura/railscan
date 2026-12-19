# frozen_string_literal: true
require "json"
require "open3"

class Guards
  attr_reader :steps, :record
  def initialize(first,second)
    @first,@second = first,second
    @steps = []
  end
  def observe(name,x)
    @steps << name
    raise "probe" if x == :raise
    x
  end
  def call
    return false unless observe(:first,@first)
    return false unless observe(:second,@second)
    @record = true
  end
end

inputs = {"nil"=>nil,"false"=>false,"0"=>0,"empty"=>"","raise"=>:raise}
cases = inputs.keys.product(inputs.keys).map do |first,second|
  obj = Guards.new(inputs[first],inputs[second])
  alias_ref = obj
  observed = begin
    obj.call.to_s
  rescue RuntimeError => e
    raise unless e.message == "probe"
    e.class.name
  end
  after = alias_ref.instance_variable_defined?(:@record) ? alias_ref.record.to_s : "unset"
  {first:first,second:second,observed:observed,steps:obj.steps,after:after}
end
bad = [cases.first.merge(steps:[:first,:second]),cases.last.merge(after:"true")]
file = ARGV.fetch(0)
File.open(file,"wx") { _1.write(JSON.generate(cases+bad)) }
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",file,"effects")
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*cases.size+[false]*bad.size
p cases.map { _1[:observed] }.tally
