require File.expand_path("witness",ARGV.fetch(0))
require "open3"
gem "rack","3.2.9"
require "rack/request"

file, line = Rack::Request::Helpers.instance_method(:base_url).source_location
bytes = File.binread(file)
defs = []
tree = Prism.parse(bytes)
raise unless tree.success?
Inventory.walk(tree.value) { |d,*| defs << d if d.name == :base_url && d.location.start_line == line }
raise unless defs.one?
row = Witness.pair(defs.first,Digest::SHA256.hexdigest(bytes))
require "rbs"
decls=RBS::Parser.parse_signature(File.read(ARGV.fetch(1))).last
raise unless decls.one? && decls.first.name.to_s=="::Rack::Request::Helpers"
ms=decls.first.members.select{|m|m.name==:base_url}
raise unless ms.one? && ms.first.kind==:instance && ms.first.overloads.one?
mt=ms.first.overloads.first.method_type
raise unless mt.to_s=="() -> #{mt.type.return_type}"
out=ARGV.fetch(2)
Dir.mkdir(out)
def test(out,name,row,ty,expected)
  file="#{out}/#{name}.json"
  File.write(file,JSON.generate(row)+"\n")
  log,status=Open3.capture2e("lean","--run",File.join(__dir__,"PairText.lean"),file,ty)
  raise log unless status.success? && !log.include?("sorryAx") && log.lines.last.chomp==expected
  puts [name,ty,expected].join(" ")
end
test(out,"real",row,mt.type.return_type.to_s,"true")
test(out,"wrong_type",row,"bool","false")
wrong=JSON.parse(JSON.generate(row))
wrong.fetch("ir").fetch("node").fetch("xs").last.fetch("node").fetch("xs")[1]["node"]["arg"]="!"
test(out,"delimiter",wrong,"::String","false")
