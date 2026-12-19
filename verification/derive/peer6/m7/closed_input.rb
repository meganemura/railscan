require_relative "forward_catalog"
input,core,out=ARGV
entries=JSON.parse(pin(input,"d8203a3a4cf50a144ecc246f66852d3cead48eb65af4ba6a9dbb81abf63c5cc0")).first(105)
positive=[]
negative=[]
entries.each do |e|
  fields=e.fetch("decoded")
  sets=fields.map do |f|
    ty=RBS::Parser.parse_type(f["ty"])
    arms=RBS::Types::Union===ty ? ty.types : [ty]
    atoms=arms.map(&:to_s)
    raise unless atoms==f["ty"].split(" | ")
    atoms.map do |atom|
      raise atom unless atom.match?(/\A(?:bool|::[A-Z]\w*(?:::[A-Z]\w*)*|:[a-z_]+|"[a-z_]+")\z/)
      {key:f.fetch("key"),atom:atom}
    end
  end
  all=sets.map(&:first)
  packet=->(args){{evidence:e,args:args}}
  positive<<packet.call([])<<packet.call(all)
  sets.flatten.each{|a|positive<<packet.call([a])}
  negative<<packet.call(all+[all.first])
  negative<<packet.call(all+[all.first.merge(key:"unlisted")])
  negative<<packet.call([all.first.merge(atom:"nil")])
  e["protectedKeys"].each{|k|negative<<packet.call([all.first.merge(key:k)])}
end
Dir.mkdir(out)
path="#{out}/packets.json"
File.write(path,JSON.generate(positive+negative))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/ClosedInput.lean",path)
raise log.lines.first(5).join[0,220] unless ok.success? && !log.include?("sorryAx")
raise unless JSON.parse(log.lines.last)==[true]*positive.size+[false]*negative.size
p [positive.size,negative.size]
