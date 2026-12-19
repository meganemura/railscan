# frozen_string_literal: true
require_relative "stage_delta"
rows = [[nil,"String",nil,nil],[nil,nil,nil,"Integer"],["String","String","String","Integer"],[nil,nil,nil,nil]].each_with_index.map do |types,i|
  {"position"=>["a.rb","sha",i,i.odd? ? i : nil],"values"=>types.map { |t| {"key"=>["A","instance","f"],"grade"=>t ? "other" : "unknown","type"=>t || "untyped"} }}
end
delta = StageDelta.compare(rows,total:4)
raise unless delta[:net] == [1,1] && delta[:changes].size == 3
raise unless delta[:transitions] == {"gained/stable"=>1,"stable/gained"=>1,"stable/changed"=>1,"stable/stable"=>1}
[rows.take(3),rows.take(3)+[rows.first]].each do |bad|
  begin
    StageDelta.compare(bad,total:4)
    raise
  rescue ArgumentError
  end
end
