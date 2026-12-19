require_relative "interval"

def interval(src)
  nodes,parents = Sites.index(src)
  call = nodes.grep(Prism::CallNode).find { _1.name == :stamp }
  row = Sites.site(call,nodes,parents).merge(sha:Digest::SHA256.hexdigest(src))
  raise unless Interval.classify(row,src+" ") == :source_changed || !row[:factory]
  Interval.classify(row,src)
end
src = "it do\n  x = create(:item)\n  x.stamp\nend"
raise unless Hash === interval(src)
[
  src.sub("x.stamp","x.stamp; x.stamp"),
  src.sub("x.stamp","change; x.stamp"),
  src.sub("x.stamp","x.stamp(change)"),
  src.sub("x.stamp","x = other; x.stamp"),
  src.sub("x.stamp","later { x.stamp }"),
  src.sub("x.stamp","x.stamp if other")
].each { |m| raise m if Hash === interval(m) }

# Same source, same lexical position. A line event can change the cell
# between setlocal and getlocal even with no intervening send.
class Sample
  def it = yield
  def create(_) = self
  def stamp = :expected
end
other = Object.new
def other.stamp = :outside
runner = Sample.new
execute = -> { runner.instance_eval(src,"interval-probe.rb",1) }
raise unless execute.call == :expected
trace = TracePoint.new(:line) do |e|
  if e.path == "interval-probe.rb" && e.lineno == 3
    e.binding.local_variable_set(:x,other)
  end
end
raise unless trace.enable { execute.call } == :outside
warn "6 exclusions, ambient rebind confirmed"
