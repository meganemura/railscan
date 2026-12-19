def via(&b)
 [1].each(&b)
 :normal
end
raise unless via { break 42 } == 42 && via { break }.nil? && via { next 42 } == :normal
raise unless via { [1].each { break 42 } } == :normal
raise unless [].each { break 42 } == []
raise unless [1].reverse_each { break }.nil?
puts "6 MRI checks"
