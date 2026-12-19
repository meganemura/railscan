require "json"
require "digest"
require "prism"
root=ARGV.fetch(0)
src=File.read("#{root}/app/models/story_image.rb")
raise unless Digest::SHA256.hexdigest(src)=="e0b132c066d2f074a912feed30a249d1c49c41fabe757e179c76fe567ec58112"
certificate=JSON.parse(File.read("tmp/native213.json"))
pins=certificate.fetch("pins")
fresh=pins.any? && pins.all?{|f,h|File.file?(f)&&Digest::SHA256.file(f).hexdigest==h}
held=ENV.fetch("HOLD","").split(",")
proof=[]
stack=[Prism.parse(src).value]
while n=stack.pop
  stack.concat(n.compact_child_nodes)
  next unless Prism::CallNode===n && %i[flatten resize insert].include?(n.name)
  name=n.name.to_s
  args=n.arguments.arguments.dup
  keys=Prism::KeywordHashNode===args.last ? args.pop.elements.map{|a|a.key.unescaped} : []
  rows=certificate.fetch("rows").select{|r|r["name"]==name && r["options"]==keys}
  ok=fresh && rows.one? && rows.first.fetch("eligible") && !held.include?("shadow_#{name}")
  held<<"single_#{name}" unless ok
  proof<<{name:,line:n.location.start_line,offset:n.location.start_offset,keys:,ok:,arity:args.size,
    assumptions:%w[native_matches_boot no_refinement stable_receiver no_late_override]}
end
raise unless proof.map{|p|p[:name]}.sort==%w[flatten insert resize]
ENV["HOLD"]=held.join(",")
load File.join(__dir__,"image206.rb")
File.write("#{root}/native214-proof.json",JSON.pretty_generate({proof:,held:,pins:}))
