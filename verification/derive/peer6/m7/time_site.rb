require_relative "forward_catalog"
require_relative "core_trace"
src=pin("#{ARGV.fetch(0)}/app/models/stats.rb","b4d0d4e2ad340ce6ac4d61480aa7fbfd1f9b1f31b742d0a17f5b79ab0401dcd9")
tree=Prism.parse(src)
raise unless tree.success?
assign=tree.value.statements.body.first.body.body.first
raise unless assign.name==:FIRST_MONTH
literal=assign.value.receiver.receiver.slice
raise unless literal=="Time.new(2012, 7, 3)"
table={}
[[2012,7,3],["2024-01-01 00:00:00"]].each do |args|
  [{},{precision:9},{in:nil},{in:nil,precision:9}].each do |kw|
    expr="Time.new("+(args.map(&:inspect)+kw.map{|k,v|"#{k}: #{v.inspect}"}).join(", ")+")"
    supplied=kw.empty? ? args : args+[kw]
    row=probe(Time,:initialize,supplied){Time.new(*args,**kw)}
    table[expr]=row.last ? "accepted" : "rejected"
  end
end
raise unless table.fetch(literal)=="accepted"
["*args","2012, 7, 3, **opts","2012, 7, 3, precision: n"].each{|s|table["Time.new(#{s})"]="unknown"}
log,status=Open3.capture2e("lean","--run","#{__dir__}/TimeSite.lean",*table.keys)
raise log unless status.success? && log.lines.map(&:strip).last(table.size)==table.values
p table.values.tally
