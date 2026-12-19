require_relative "array_consumers"
steps = [[:push,"::Integer"],[:reverse!],[:pop],[:shift],[:reverse!]]*400
3.times do
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  p [ArrayConsumers.endpoints(["::String"],steps,:last),Process.clock_gettime(Process::CLOCK_MONOTONIC)-start]
end
