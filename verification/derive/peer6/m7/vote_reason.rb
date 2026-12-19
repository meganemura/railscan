require_relative "forward_catalog"
require "action_controller"
require "rack/mock"
app,out=ARGV
src=pin("#{app}/app/models/vote.rb","b23304fcfdc2b7eda975c7d1fca8a51ee234b3d0d5f8d0294284d50f3600ab77")
all=[Prism.parse(src).value]
all.each { |n| all.concat(n.compact_child_nodes) }
reasons=all.grep(Prism::ConstantWriteNode).select { |n| %i[COMMENT_REASONS STORY_REASONS].include?(n.name) }.map do |n|
  raise unless n.value.name==:freeze
  n.value.receiver.elements.to_h do |e|
    raise unless Prism::StringNode===e.key && Prism::StringNode===e.value
    [e.key.unescaped,e.value.unescaped]
  end
end
raise unless reasons.size==2 && reasons.all? { |r| r.key?("S") }
def params(query)
  controller=ActionController::Base.new
  controller.request=ActionDispatch::Request.new(Rack::MockRequest.env_for("/?#{query}"))
  controller.params
end
["reason=S","reason=","reason[]=S","reason[k]=S",""].each do |q|
  k=params(q)[:reason]
  raise unless reasons.all? { |r| !!r[k]==["reason=S","reason="].include?(q) }
end
traces=(0..3).flat_map { |n| %w[keep string clear unknown].repeated_permutation(n).to_a }
file="#{out}/reason.json"
File.write(file,JSON.generate(traces))
log,status=Open3.capture2e("lean","--run","#{__dir__}/VoteReason.lean",file)
raise log unless status.success?
types=JSON.parse(log.lines.last)
raise unless types.size==traces.size
traces.zip(types).each do |ops,ok|
  p=params("reason=S")
  raise unless reasons.all? { |r| r[p[:reason]] }
  alias_ref=p
  ops.each do |op|
    case op
    when "keep" then alias_ref[:other]=1
    when "string" then alias_ref[:reason]="new"
    when "clear" then alias_ref.delete(:reason)
    when "unknown" then alias_ref[:reason]=["S"]
    end
  end
  raise unless ok==(p[:reason].nil? || String===p[:reason])
end
p types.tally
p traces.zip(types).count { |ops,ok| ok && ops.include?("unknown") }
