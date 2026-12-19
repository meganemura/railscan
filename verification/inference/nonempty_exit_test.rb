require_relative "nonempty_exit"
require "timeout"
src = <<~SRC
  def collect_one
    Timeout.timeout(2) do
      xs = inputs
      xs.each do |x|
        return project(x)
      rescue ArgumentError
        raise if x == xs.last
      end
    end
  rescue ArgumentError
    raise RuntimeError
  end
SRC
def prove(src)
  t = Prism.parse(src)
  raise unless t.success?
  NonemptyExit.loop_exit(t.value.statements.body.first,:inputs)
end
raise unless prove(src).fetch(:callee)==:project
raise if prove(src.sub("xs.last","xs.first"))
raise if prove(src.sub("return project","project"))
raise if prove(src.sub("raise if","next if"))
raise if prove(src.sub("raise RuntimeError","nil"))
raise if prove(src.sub("xs = inputs","xs = []"))
obj = Class.new do
  attr_accessor :inputs
  def project(x)
    raise ArgumentError if x=="bad"
    x
  end
end.new
obj.singleton_class.class_eval(src)
obj.inputs = []
raise unless obj.collect_one==[]
obj.inputs = %w[bad good].freeze
raise unless obj.collect_one=="good"
obj.inputs = %w[bad bad].freeze
begin
  obj.collect_one
  raise "unexpected fallthrough"
rescue RuntimeError => e
  raise unless e.cause.is_a?(ArgumentError)
end
