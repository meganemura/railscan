require_relative "zero_slice"
src = "def cut(w); n = 3; [w].map { |s| s[0, n] }; end"
raise unless slices(src).size == 1
["n = -1", "n = 3; n -= 5", "n = 3; n = -1 if w", "n = 3; [1].each { n = -1 }",
 "n = 3; binding.local_variable_set(:n,-1)", "n = 3; n, = [-1]", "n = 3; /(?<n>x)/ =~ w"].each do |replacement|
  raise replacement unless slices(src.sub("n = 3", replacement)).empty?
end
raise unless slices(src.sub("|s|", "|s; n|")).empty?
raise unless slices(src.sub("[0,", "[1,")).empty?
["", "x", "日本語"].product([0,1,3,10]).each { |s,n| raise unless s[0,n].is_a?(String) }
raise unless ""[1,3].nil? && "x"[0,-1].nil?
