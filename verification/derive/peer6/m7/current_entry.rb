require "prism"
require "digest"
require "json"
require "open3"
app,projection,dir=ARGV
raw=File.read("#{projection}/decoded.json")
raise unless Digest::SHA256.hexdigest(raw)=="46c3189681e0b20623ca62996d6558c543fa12edc5eab9e6c0338ac95077bba3"
rows=JSON.parse(raw)
sources={"Current.user = access_token.user"=>[149,"oauth/access_token","(::Oauth::AccessToken | nil)"],
         "Current.user = api_token.user"=>[150,"api_token","::ApiToken?"],
         "self.user = session.user"=>[261,"session","::Session"]}
writes={}
pins={}
assocs={}
Dir.chdir(app) do
  Dir["app/**/*.rb"].sort.each do |file|
    pins[file]=Digest::SHA256.file(file).hexdigest
    ast=Prism.parse_file(file)
    raise unless ast.success?
    todo=[ast.value]
    until todo.empty?
      n=todo.pop
      todo.concat(n.compact_child_nodes)
      next unless Prism::CallNode===n
      if n.name==:user=
        id,model,ty=sources.fetch(n.slice)
        raise if writes.key?(id) || rows.fetch(id-2)["type"]!=ty
        writes[id]=[file,n.location.start_offset,n.location.end_offset,n.slice,model]
      elsif n.slice=="belongs_to :user" && n.name==:belongs_to && !n.receiver
        assocs[file]=n.location.start_offset
      end
    end
  end
end
raise unless writes.keys.sort==[149,150,261]
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
premises=["ordinary reset and restore in one context","all committed writes covered, including callbacks and external stores",
  "stable User membership, truthful token guards, no rebind, ordinary successful session assignment"]
writes.each do |id,(file,start,finish,_,model)|
  path="app/models/#{model}.rb"
  premises.concat(["slot:#{id}","write:#{pins[file]}:#{start}:#{finish}",
    "belongs_to User or nil:#{pins[path]}:#{assocs.fetch(path)}"])
end
all=JSON.parse(File.read("#{dir}/ledger.json"))
selected=all.select{|_,c|c["fallback"]==%w[::User nil]}
raise unless selected.keys.map(&:to_i).sort==[160,162,164,176,178]
selected.each_value do |c|
  prior=c["requires"].pop
  raise unless prior.start_with?("CurrentAttributes user reset")
  c["requires"].concat(premises)
end
live=all.values.flat_map{|c|c["requires"]}.uniq
sets=[live]+premises.map{|k|live-[k]}
tests=sets.flat_map{|ls|all.values.map{|c|[ls,c]}}
file="#{dir}/writes.json"
File.write(file,JSON.generate(tests))
File.write("#{dir}/stores.json",JSON.pretty_generate({writes:writes,rules:all}))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"EntryJoin.lean"),file)
raise log unless ok.success? && !log.include?("sorryAx")
out=JSON.parse(log.lines.last).each_slice(all.size).to_a
raise unless out.shift==[true]*9 && out.all?{|a|a==all.keys.map{|k|!selected.key?(k)}}
p [writes.size,premises.size,tests.size,out.flatten.tally]
