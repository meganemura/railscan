# frozen_string_literal: true
require "json"
dir = ARGV.fetch(0)
trace = JSON.parse(File.read("#{dir}/oracle/trace.json"))
raise unless trace.size == 9
def classify(report,trace)
  errors = report.fetch("entries").group_by do |msg|
    Integer(msg.match(%r{\Aapp/probes.rb:(\d+):\d+: \[error\]})[1])
  end
  trace.map do |row|
    start = row.fetch("start")
    name = row.fetch("key").first
    send = report.fetch("calls").select do |k,_,_|
      k[1]["line"] == start && k[3] == "new"
    end
    send = send.min_by(1) { |k,_,_| k[1]["column"] }
    raise unless send.one?
    ok = !errors.key?(start) && send.first[1] == "typed"
    exact = errors.fetch(start+1,[]).any? { _1.include?("type `#{name}` as an argument of type `nil`") }
    [name,ok,exact,errors.key?(start+2),errors.key?(start+3),send.first.last]
  end
end
def audit(dir,reader,trace)
  read = ->(name) { JSON.parse(File.read("#{dir}/#{reader}-#{name}.json")) }
  public_view = read.call("oracle").first
  direct = read.call("direct").first
  raise unless public_view["entries"] == direct["entries"] && public_view["calls"].tally == direct["calls"].tally
  keep,drop = read.call("oracle").map { classify(_1,trace) }
  raise unless keep.all? { |n,a,b,c,d,_| a && b && c && d == (n != "::Parcel") }
  raise unless keep.zip(drop).count { |x,y| x != y } == 8
  base,removed = read.call("real")
  raise unless base["calls"].size == 314 && base["entries"].empty?
  raise unless base["calls"].count { _1[1] == "typed" } == 313
  raise unless removed["added"].empty?
  lost = removed["lost"].map { |k| k.values_at(0,1,3) }.sort_by(&:to_s)
  raise unless lost.uniq.size == 7 && lost.all? { _1.last == "new" }
  {keep:keep,drop:drop,lost:lost,diagnostics:removed["entries"].size}
end
a,b = %w[scarp steep].map { audit(dir,_1,trace) }
raise unless a == b
puts JSON.pretty_generate(a)
