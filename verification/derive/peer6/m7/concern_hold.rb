require "json"
require "digest"
require "open3"
graph,projection,out=ARGV
def pinned(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
rows=pinned("#{projection}/decoded.json","73e6035dd3171c994ab68e9e1825c3a375413b5597fd0451822165b2c6bd47fe")
rules,_=pinned("#{graph}/cuts.json","4e88f16d1071821d72ceabdaa3e35e2bdb7a64ec305c33e108061f55dbfe68c3")
held=rows.select{|r|r["key"].first.end_with?("::ClassMethods")}.map{|r|r["line"]}
raise unless held.size==41
if ARGV[3]=="exact"
  # Peer 4, WB1686 gap.matched, 6c7dcd6c-12d3-40bb-85da-4271f9f9d3dc
  keys=File.readlines(File.join(__dir__,"concern_1686.txt"),chomp:true)
  raise unless keys.size==17 && keys.uniq.size==17
  held=keys.flat_map do |key|
    owner,name=key.split("#")
    matches=rows.select{|r|r["key"].take(3)==[owner,"false",name]}
    raise key unless matches.count{|r|r["key"].last=="return"}==1
    matches.map{|r|r["line"]}
  end.sort
  raise unless held.size==37 && held.uniq.size==37
end
slots=rules.filter_map do |rule|
  i=rule["head"]
  next unless i.between?(2,944)
  raise unless rule["type"]==rows[i-2]["type"]
  i
end
raise unless slots.size==678
# Sidecar only: do not rewrite declarations. Keep local and atomic effects distinct.
def saturate(rules,drop)
  live=[]
  loop do
    n=live.size
    rules.each do |r|
      h=r["head"]
      next if live.include?(h) || drop.include?(h) || !r["current"]
      live<<h if (r["needs"]-live).empty?
    end
    return live if live.size==n
  end
end
live=saturate(rules,held)
lost=slots-live
extra=lost-held
groups=rules.select{|r|r["stage"]=="edited-group" && !live.include?(r["head"])}
atomic=groups.flat_map{|r|r["needs"]}.uniq
cases=[{dropIds:held,kept:live}]+lost.map{|i|{dropIds:held,kept:live+[i]}}
Dir.mkdir(out)
file="#{out}/cases.json"
File.write(file,JSON.generate([rules,cases]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Withdraw.lean"),file)
raise log[0,500] unless ok.success? && !log.include?("sorryAx") &&
  JSON.parse(log.lines.last)==[true]+[false]*lost.size
audit=rows.map do |r|
  i=r["line"]
  reason=if held.include?(i) then "owner body not established"
  elsif lost.include?(i) then "depends on held owner"
  elsif atomic.include?(i) then "group held"
  elsif !slots.include?(i) then "outside graph"
  else "no tracked path; completeness not established"
  end
  r.slice("line","key","type").merge(verified:false,reason:reason)
end
File.write("#{out}/hold.json",JSON.pretty_generate(audit))
p audit.map{|r|r[:reason]}.tally
p [extra,atomic-lost]
