load File.join(__dir__,"vote149.rb")
root = ARGV.fetch(0)
proof = JSON.parse(File.read("#{root}/vote149-proof.json"))
file = "app/models/vote.rb"
src = File.read("#{root}/#{file}")
rules = {
  111=>["story.id","::Story"],
  145=>["t.user_id","::Comment|::Story"],
  146=>["t.user_id","::Comment|::Story"],
  148=>["t.update_score_and_recalculate!","::Comment|::Story"]
}
raise unless proof.fetch("sites").all? do |site|
  args = site.fetch("args")
  (args["story"]=="self" && args["update_counters"]=="false") ||
    (args["story"]=="@story" && !args.key?("update_counters")) ||
    (args["comment"]=="@comment" && !args.key?("update_counters"))
end
lines = rules.filter_map do |line,(expr,types)|
  next unless proof.fetch("ok").fetch("inputs")
  offset = src.lines.take(line-1).join.bytesize + src.lines[line-1].byteindex(expr)
  "#{offset}\t#{expr.split('.').first}\tjoint:#{types}"
end
File.write("#{root}/pair.tsv",[file,*lines].join("\n")+"\n\n"+src)
File.write("#{root}/prepair.tsv",File.read("tmp/pre-pair151.tsv"))
ARGV.replace([root,"prepair","pair"])
load File.join(__dir__,"merge_sites.rb")
