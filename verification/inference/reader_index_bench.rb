require "sigfactory/assigned"
n = Integer(ARGV.fetch(0))
text = (1..n).map { |i| "class C#{i};attr_reader :label;def initialize(user);@label=user;end;def value;label;end;end" }.join("\n")
t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
rows=Sigfactory::Assigned.variables({"perf.rb"=>text},[])
p [n,rows.count(&:settled?),Process.clock_gettime(Process::CLOCK_MONOTONIC)-t]
