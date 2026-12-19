require "sigfactory/assigned"
n = Integer(ARGV.fetch(0))
text = (1..n).map { |i| "class C#{i} < C#{i-1}; attr_reader :label; end" }.join("\n")
t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
code = Sigfactory::Assigned::Code.new({"perf.rb"=>text})
p [n,code.family("::C1").size,Process.clock_gettime(Process::CLOCK_MONOTONIC)-t]
