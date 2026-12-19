require File.expand_path("verification/derive/inventory")
require "fileutils"
root,src,out = ARGV
rows = Inventory.measure(root,src)
facts = JSON.parse(File.read("#{root}/stream.json"))
raise unless facts.one?
fact = facts.first
r = rows.fetch(rows.index { _1[:key].map(&:to_s) == fact["key"] })
raise unless r[:sha] == fact["dependencies"].first["sha"] && r[:site].first == fact["dependencies"].first["line"]
pool = fact.fetch("pool")
ns,name = pool.split("::")
raise unless pool.match?(/\A[A-Z]\w*::[A-Z]\w*\z/)
loc = r[:member].overloads.first.method_type.type.return_type.location
raise unless loc.source == "untyped"
Dir.mkdir(out)
FileUtils.cp_r(src,"#{out}/sig")
file = "#{out}/sig/#{r[:file]}"
text = File.read(file)
text[loc.start_pos...loc.end_pos] = "(::#{pool} | nil)"
File.write(file,text)
File.write("#{out}/sig/_stream_nominal.rbs","module ::#{ns}\nend\nclass ::#{pool}\nend\n",mode:"wx")
after = Inventory.measure(root,"#{out}/sig")
raise unless after.sum { _1[:typed] } == rows.sum { _1[:typed] } + 1
File.write("#{out}/proof.json",JSON.pretty_generate(fact.merge(result:pool+" | nil",name_byte:r[:node].name_loc.start_offset)))
p Inventory.summary(after)
