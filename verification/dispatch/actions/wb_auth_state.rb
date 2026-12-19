require "json"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
files=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
pins={"app/controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
 "app/controllers/concerns/authentication/token_lookup.rb"=>"49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250",
 "app/models/oauth/scoped.rb"=>"27308822b1faade4f9d91ae333a53496ef9cc4d5fd04e87111f072ecb38b1053"}
pins.each { |p,h| raise p unless files[p]==h && Digest::SHA256.file(root+"/"+p).hexdigest==h }
# Arbitrary callback order and prefixes. A failing operation can stop at any state.
def closure(revoke)
  paths={[:none,:unset]=>[]}
  paths[[:oauth,:nil]]=[:dirty_entry] if revoke=="fresh"
  queue=paths.keys
  until queue.empty?
    state=queue.shift
    tag,cache=state
    edges={session:[:session,cache]}
    if cache==:unset
      edges[:miss]=[tag,:nil]
      edges[:hit]=[tag,:token]
    end
    edges[:oauth]=[:oauth,cache] if cache==:token
    edges[:api]=[:api,cache] if cache==:nil
    edges[:mutate_tag]=[:oauth,cache] if revoke=="tag"
    edges[:overwrite]=[tag,:nil] if revoke=="cache"
    edges.each do |op,dest|
      next if paths.key?(dest)
      paths[dest]=paths.fetch(state)+[op]
      queue << dest
    end
  end
  bad=paths.find { |(tag,cache),_| tag==:oauth && cache!=:token }
  {reachable:paths.to_a,unsafe:bad}
end
proof=[nil,"fresh","tag","cache"].map { |k| [k||"closed",closure(k)] }.to_h
raise if proof["closed"][:unsafe] || proof.values.drop(1).any? { !_1[:unsafe] }
# Non-nil at the site needs stronger premises than bool on normal return.
guard=%w[fresh tag cache]+["fresh access cache","only token or nil","standard inquiry","ordinary private dispatch","Scoped#admin?"]
site={line:130,receiver:"Oauth::AccessToken",candidate:"Oauth::Scoped#admin?",
  requires:guard,active:!guard.include?(ENV["REVOKE"]),global_non_nil:false}
raise unless File.read(base+"/oauth/scoped.rbs").include?("def admin?: () ?{ (?) -> untyped } -> bool")
raise unless File.read(base+"/oauth/access_token.rbs").include?("include ::Oauth::Scoped")
src=File.read(base+"/authentication.rbs")
inquiry=["standard inquiry","ordinary private dispatch","fresh access cache"]
cookie=["cookie delete returns prior string or nil"]
plans={
 "admin_access?"=>["bool",inquiry+["only token or nil","nil.admin? raises","Scoped#admin?"]],
 "post_authenticating_url"=>["::String",["session return URL only from request.url or absent","root_url"]],
 "remove_authentication_cookie"=>["::String?",cookie],
 "terminate_current_session"=>["::String?",cookie+["stable private dispatch"]]
}
changes={}
plans.each do |name,(type,deps)|
  next if deps.include?(ENV["REVOKE"])
  prefix="private def #{name}: () ?{ (?) -> untyped } -> "
  raise name unless src.sub!(prefix+"untyped",prefix+type)
  changes[name]=[type,deps]
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/authentication.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:,pins:,site:,proof:,changes:,verified:false,rename:false,
 assumptions:["stable Rails dispatch; no nil extension","closed request cache writes","guard requires no alias writes to mutable inquiry or other tag setters"]}))
p [proof.transform_values { _1[:unsafe] },site[:active],changes.keys]
