require_relative "finder259"
["Story","Comment"].each do |model|
  label="host/arm"
  base=Finder259.bounds("host",model,{label=>[]},[])
  needs=base[:arms].first[:supports].flatten.uniq
  raise unless Finder259.bounds("host",model,{},[])[:result]=="untyped"
  raise unless Finder259.bounds("host",model,{label=>needs},["standard_find"])[:result]=="untyped"
  count=0
  (0..needs.size).each do |n|
    needs.combination(n) do |waived|
      retained=needs-waived
      stable=waived.none?{|key|key.include?("/preserves_truth/")}
      missing=retained.include?("standard_missing") && retained.any?{|key|key.start_with?("Array/missing/")}
      exact=retained.include?(label+"/scalar") || (stable && missing)
      r=Finder259.bounds("host",model,{label=>needs},waived)
      raise waived.inspect unless (r[:result]=="::#{model}?")==exact
      count+=1
    end
  end
  # One branch can rely on its scalar argument, the other on an effect proof.
  mixed={label=>[label+"/scalar"],"b"=>needs.map{|x|x.sub(label,"b")}.reject{|x|x.end_with?("/scalar")}}
  raise unless Finder259.bounds("host",model,mixed,[])[:result]=="::#{model}?"
  raise unless Finder259.bounds("host",model,mixed,["b/preserves_truth/lookup"])[:result].include?("Array")
  p [model,count]
end
