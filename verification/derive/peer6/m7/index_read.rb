require "open3"
require "json"
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"IndexExit.lean"))
raise log unless status.success? && !log.include?("sorryAx")
targets=log.lines.grep(/^::/).map{|line|line.chomp.split("\t")}
raise unless targets.size==9 && targets.map{|r|r.take(4)}.uniq.size==9
_,actual=JSON.parse(File.read(ARGV.fetch(0)))
def agrees(rows,targets)
  by_key=rows.group_by{|r|JSON.parse(r.fetch("key"))}
  rows.size==943 && by_key.size==943 && targets.all? do |t|
    by_key[t.take(4)]&.first&.fetch("value")==t.fetch(5)
  end
end
raise unless agrees(actual.reverse,targets)
targets.each do |t|
  i=actual.index{|r|JSON.parse(r["key"])==t.take(4)}
  %w[key value].each do |field|
    changed=actual.dup
    changed[i]=actual[i].merge(field=>(field=="key" ? JSON.generate(t.take(3)+["other"]) : "untyped"))
    raise if agrees(changed,targets)
  end
end
puts "9 keyed normal results/inputs, 18 mutations rejected"
