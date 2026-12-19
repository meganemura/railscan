require "json"
require "digest"
require "rbs"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
pins={
 "app/models/oauth/client.rb"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890",
 "app/models/oauth/refresh_token.rb"=>"57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88",
 "app/jobs/application_job.rb"=>"d51e125007521b0f59765422cf3cf949b59b2054cdac6567a95b4a7aeaf1d722",
 "app/jobs/oauth/prune_clients_job.rb"=>"2d2c9fb7069d9f68116d4719cca9f7f30d52bc7db285d34a1314f8e292229d8c"}
pins.each { |p,d| raise p unless facts["inputs"]["files"][p]==d && Digest::SHA256.file(root+"/"+p).hexdigest==d }
model=facts["models"].find { _1["name"]=="Oauth::RefreshToken" }
key=model["attributes"].find { _1["name"]=="client_id" }
raise unless key["reads"]=="::Integer"
client="oauth/client.rbs"
job="oauth/prune_clients_job.rbs"
raise unless File.read(base+"/"+client).include?("def self.prune_unused: () ?{ (?) -> untyped } -> ::Integer")
# No dependency from the enqueue result to the performed job's return type.
plans={
 "prune_unused_later"=>[client,"(::Oauth::PruneClientsJob | false)",[pins.values[0],"ApplicationJob:lookup","ActiveJob.perform_later","enqueue failure returns false"]],
 "perform"=>[job,"::Integer",["Oauth::Client.prune_unused","perform:direct call"]],
 "connected_user_counts"=>[client,"::Hash[::Integer, ::Integer]",[pins.values[0],pins.values[1],"RefreshToken.active",
   "single group client_id","where client_id IN subquery excludes SQL NULL","distinct.count(:user_id)","no ambient grouping or async"]]
}
plans.values_at("perform","prune_unused_later").each { _1.last.concat(pins.values.last(2)) }
changes=plans.reject { |k,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(file,ret,_)|
  path=out+"/"+file
  text=File.read(path)
  defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    .select { _1.name.to_s==name }
  raise unless defs.size==(file==client ? 3 : 1)
  defs.map { _1.overloads.fetch(0).method_type.type.return_type.location }.sort_by(&:start_pos).reverse_each do |loc|
    raise unless loc.source=="untyped"
    text[loc.start_pos...loc.end_pos]=ret
  end
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write(out+".json",JSON.pretty_generate({boot:Digest::SHA256.file(full+"/facts.json").hexdigest,key:,plans:,changes:,
 verified:false,rename:false,assumes:["ordinary inherited dispatch and Rails contracts","stable prior signatures and generated relation forwarding","normal returns only"]}))
p changes.keys
