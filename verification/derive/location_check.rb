# frozen_string_literal: true
require_relative "bridge133"
require "open3"

# Consume only the selector's same-boot output. Location agreement is not
# evidence of completeness, dynamic dispatch or type correctness.
root, ledger, file, out = ARGV
a = JSON.parse(File.read(ledger))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
key = ->(r) { [r[:key][0],r[:key][1]=="singleton",r[:key][2]] }
site = ->((owner,single,name),(path,line,sha)) {
  {owner:owner,single:single,name:name,path:path,line:line,sha:sha}
}
expected = ->(r) { site.call(key.call(r),[r[:path],r[:site].first,r[:sha]]) }
groups = rows.group_by { key.call(_1) }
control = file == "--synthetic"
locations = control ? {} : JSON.parse(File.read(file),allow_duplicate_key:false)
raise unless Hash === locations && locations.values.all? { Array === _1 && _1.size == 3 }
xs = rows.map do |r|
  k = key.call(r)
  loc = locations[JSON.generate(k)]
  {expected:expected.call(r),candidates:groups.fetch(k).map(&expected),
    observed:control ? expected.call(r) : loc && site.call(k,loc)}
end
Dir.mkdir(out)
input = "#{out}/sites.json"
mutations = []
if control
  x = xs.find { _1[:candidates].one? }
  mutations = [x.merge(candidates:x[:candidates]*2),x.merge(observed:nil)]
  x[:expected].each do |k,v|
    bad = case v
    when String then v+"!"
    when Integer then v+1
    else !v
    end
    mutations << x.merge(observed:x[:expected].merge(k=>bad))
  end
end
File.write(input,JSON.generate(xs+mutations))
log,ok = Open3.capture2("lean","--run","#{__dir__}/LocationCheck.lean",input)
raise log unless ok.success?
flags = JSON.parse(log.lines.last)
raise unless flags.length == xs.length+mutations.size && flags.drop(xs.size).all?(false)
audit = rows.zip(flags).map do |r,flag|
  {ids:r[:slots].map { _1[:index] },aligned:flag,derived:r[:slots].count { a[_1[:index]].last }}
end
raise if control && audit.none? { _1[:aligned] }
summary = {synthetic:control,total:a.size,rejected_controls:mutations.size,
  aligned_methods:audit.count { _1[:aligned] },aligned_slots:audit.sum { _1[:aligned] ? _1[:derived] : 0 }}
File.write("#{out}/audit.json",JSON.generate({summary:summary,rows:audit,log:log,
  ledger:Bridge133.sha(ledger),locations:control ? nil : Bridge133.sha(file)}))
p summary
