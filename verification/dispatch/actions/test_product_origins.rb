# Verify positional orientation and invalidate on aliases that mutate the list.
labels=["sample",nil]
paths=[:first,:second]
left=labels.product(paths).map { |label,path| label }
right=paths.product(labels).map { |path,label| label }
raise unless left==["sample","sample",nil,nil] && right==labels*2
raise if paths.product(labels).map(&:first)==right
snapshot=paths.product(labels)
other=labels
other<<42
raise unless snapshot.none? { |_,v| Integer===v }
raise unless paths.product(labels).any? { |_,v| Integer===v }
puts "order, nil, pre/post construction mutation OK"
