require "json"
require "digest"
require "open3"
graph,latest,out=ARGV
def read(path,sha)
  raw=File.read(path)
  raise unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
j=read("#{graph}/impact.json","f820ab9097efc3c6c60cc8d67a537746ccd2b04e94a50bee47eca922ef1cedd8")
rows=read("#{latest}/decoded.json","b831ff4031ef0db369d221b00673c398f9aa9ad4439e1bd6fd2526f0858cef3b")
old=read("#{graph}/decoded.json","f6a6a7c72bc58f8767f7459374c7d13f6d5e90a0b0930c7daf77f5fbc74fd1a0")
rules=j["rules"].values
roots=j["seeds"].keys.map(&:to_i)
all=roots.map{|i|{head:i,needs:[],current:true}}+rules
cases=[]
negative=[]
report=[[750002],[750002,600002,600004,600025,600030]].map do |drop|
  raise unless (drop-roots).empty?
  kept=roots-drop
  loop do
    n=kept.size
    rules.each{|r|kept<<r["head"] if !kept.include?(r["head"]) && (r["needs"]-kept).empty?}
    break if kept.size==n
  end
  cases<<{dropIds:drop,kept:kept}
  lost=rules.reject{|r|kept.include?(r["head"])}
  lost.each{|r|negative<<{dropIds:drop,kept:kept+[r["head"]]}}
  ids=lost.select{|r|r["stage"]=="edited-group"}.flat_map{|r|r["needs"]}
  slots=lost.map{|r|r["head"]}.select{|id|id<1000000}
  p [slots,ids.size]
  [drop,ids.map do |i|
    row=rows.fetch(i-2)
    raise unless old.fetch(i-2)["key"]==row["key"] && j["rules"].fetch(i.to_s)["type"]==row["decoded"]
    [i,slots.include?(i),row["key"],j["rules"].fetch(i.to_s)["type"],row["decoded"]]
  end]
end
File.write(out,JSON.generate([all,cases+negative]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Withdraw.lean",out)
raise log[0,260] unless ok.success? && JSON.parse(log.lines.last)==[true,true]+[false]*negative.size
File.write(out+".report",JSON.pretty_generate(report))
p negative.size
