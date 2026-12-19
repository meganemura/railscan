# Ruby 3.4 control. Separate pre-call conversion from target arity.
class KeywordControl
  attr_reader :entered
  def forward(...)
    @entered=true
    target(...)
  end
  def eager(**kwargs)
    @entered=true
    target(**kwargs)
  end
  def target
    :ok
  end
end
class Convert
  def initialize(value)
    @value=value
  end
  def to_hash
    @value
  end
end
expected=[
  [{},:ok],[nil,:ok],[{x:nil},ArgumentError],[{"x"=>nil},ArgumentError],
  [false,TypeError],[[],TypeError],[Convert.new({}),:ok],
  [Convert.new({x:false}),ArgumentError],[Convert.new(nil),TypeError]
]
expected.each do |input,want|
  sample=KeywordControl.new
  actual=begin
    sample.forward(**input)
  rescue ArgumentError,TypeError=>e
    e.class
  end
  raise unless actual==want && sample.entered
  strict=KeywordControl.new
  result=begin
    strict.eager(**input)
  rescue ArgumentError,TypeError=>e
    e.class
  end
  raise unless result==want && !!strict.entered==(want!=TypeError)
end
p expected.map(&:last).tally

class Depending
  def initialize(receiver)
    @receiver=receiver
  end
  def to_hash
    @receiver.entered ? {x:1} : {}
  end
end
a,b=KeywordControl.new,KeywordControl.new
raise unless a.eager(**Depending.new(a))==:ok
begin
  b.forward(**Depending.new(b))
  raise "expected target arity failure"
rescue ArgumentError
  raise unless b.entered
end
