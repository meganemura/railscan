require "json"
file=ARGV.fetch(0)
j=JSON.load_file(file)
# Handwritten independent zero-arity dispatch control.
class Forwarder
  def call(...)
    target(...)
  end
  def target
    true
  end
end
s=Forwarder.new
unknown=1
kw={x:1}
pos=[1]
cases={
  ""=>-> { s.call }, " { 1 }"=>-> { s.call { 1 } },
  "(1)"=>-> { s.call(1) }, "(x: 1)"=>-> { s.call(x: 1) },
  "(unknown)"=>-> { s.call(unknown) }, "(x: unknown)"=>-> { s.call(x: unknown) },
  "(**{})"=>-> { s.call(**{}) }, "(*[])"=>-> { s.call(*[]) },
  "(*[unknown])"=>-> { s.call(*[unknown]) }, "(**{x: unknown})"=>-> { s.call(**{x: unknown}) },
  "(**{x: 1})"=>-> { s.call(**{x: 1}) }, "(*[1])"=>-> { s.call(*[1]) },
  "(**kw)"=>-> { s.call(**kw) }, "(*pos)"=>-> { s.call(*pos) }
}
raise unless j["forms"]==cases.keys && j["keys"].size==9
bad=cases.values.each_index.select do |i|
  begin
    cases.values[i].call
    false
  rescue ArgumentError
    true
  end
end
raise unless bad.size==10
j["logs"].each do |log|
  errors=log.select{|x|x.last=="error"}.map{|x|x.take(2)}
  expected=(0...9).to_a.product(bad)
  p [errors.size,(expected-errors).size,(errors-expected).size,log.size-errors.size]
end
