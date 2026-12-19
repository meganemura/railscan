require "json"
require "rbs"
rows=JSON.parse(File.read(ARGV.fetch(0)))
out=ARGV.fetch(1)
hold=ENV.fetch("HOLD","").split(",")
chosen=rows.select{|r|r[3]=="single" && r[4]==["::String"] && !hold.include?(r.first)}
rows.select{|r|r[3]=="single" && r[4]==["::String"]}.group_by{|r|r[6]}.each do |path,group|
  src="tmp/allbool/#{path}"
  dest="#{out}/#{path}"
  lines=File.readlines(src)
  group.each do |id,name,i,_,_,_,_,line|
    next if hold.include?(id)
    old=lines.fetch(line-1)
    raise old unless name && old.scan(/\buntyped #{Regexp.escape(name)}\b/).size==1
    lines[line-1]=old.sub(/\buntyped #{Regexp.escape(name)}\b/,"::String #{name}")
  end
  RBS::Parser.parse_signature(lines.join)
  File.write(dest+".new",lines.join)
  File.rename(dest+".new",dest)
end
p [chosen.size,chosen.map(&:first).uniq.size]
File.write("#{out}/projection.json",JSON.generate({chosen:,hold:,requires:%w[complete_entries stable_lookup unchanged_arguments no_forwarders],verified:false,rename:false}))
