load File.join(__dir__,"strings223.rb")
ENV["AFTER_DOM"]="1"
load File.join(__dir__,"try224.rb")
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
file="app/models/story.rb"
src=File.read("#{root}/#{file}")
base=File.read("#{root}/merged.tsv")
records=base.split("\0")
record=records.find{|r|r.lines.first.chomp==file}
head=record.split("\n\n",2).first
proof=[]
{1218=>"shorter_suffix",1222=>"three_character_match"}.each do |line,reason|
  deps=[reason,"stable_lengths","core_string_slice"]
  text=src.lines[line-1].strip.delete_prefix("title = ")
  offset=src.lines.take(line-1).join.bytesize+src.lines[line-1].index(text)
  active=!held.intersect?(deps)
  proof<<{line:,offset:,text:,deps:,active:}
  head+="\n#{offset}\t#{text}\tzero_slice" if active
end
File.write("#{root}/merged.tsv",(records-[record]+[head+"\n\n"+src]).join("\0"))
File.write("#{root}/slice225-proof.json",JSON.pretty_generate(proof))
