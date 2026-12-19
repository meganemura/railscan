# Scalarized fallback after destructuring a two-row bounded projection.
def pair(rows,maximum,count)
  left,right=rows
  left ||= maximum
  right ||= left + count.succ
  [left,right]
end
normal=errors=0
[[],[1.0],[1.0,2.0]].product([nil,3.0],[1,4]).each do |rows,maximum,count|
  begin
    result=pair(rows,maximum,count)
    raise unless result.all?{|x| Float===x}
    normal+=1
  rescue NoMethodError => e
    raise unless rows.empty? && !maximum && e.name==:+
    errors+=1
  end
end
raise unless [normal,errors]==[10,2]
raise unless pair([nil,2.0],nil,1).first.nil?
raise unless (0.0 / 0).nan?
p [normal,errors]
