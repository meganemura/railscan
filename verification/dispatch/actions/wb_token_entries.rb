require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,peer,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
digest = Digest::SHA256.file(peer).hexdigest
raise unless digest=="da786fe0a56f46320590b192d7f5957abd6be09c8f38cb520bfe9e4d463d76e2"
entries = File.readlines(peer,chomp:true).drop(1).to_h do |line|
  *key,type = line.split("\t")
  [key,type]
end
edges = {}
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && %i[generate! issued_to?].include?(n.name)
      tag = "#{File.basename(path)}:#{n.location.start_line}"
      raise if edges.key?(tag)
      edges[tag] = [path,id,n.name,n.receiver&.slice,n.arguments.arguments.map(&:type)]
    end
    false
  end
end
raise unless edges.size == 11
inputs = {}
sources = %w[access_token refresh_token authorization_code client].to_h do |stem|
  src = File.read("#{base}/oauth/#{stem}.rbs")
  inputs[stem] = Digest::SHA256.hexdigest(src)
  [stem,src]
end
blocked = ENV.fetch("REVOKE","").split
def check(src,name,suffix)
  rows = src.lines.grep(/^  (?:%a\{pure\} )?def #{Regexp.escape(name)}: /)
  rows.any? && rows.all? { _1.chomp.end_with?(suffix) }
end
a,r,c,k = sources.values
blocked << "callback" unless check(k,"self.find_by_client_id"," -> (::Oauth::Client | nil)")
blocked << "access" unless check(a,"self.find_by_raw_token"," -> (::Oauth::AccessToken | nil)")
blocked << "refresh" unless check(r,"self.find_by_raw_token"," -> (::Oauth::RefreshToken | nil)")
blocked << "forward" unless r.include?("def self.find_presented!: (untyped raw_token, client: ::Oauth::Client?,")
blocked << "association" unless check(a,"refresh_token"," -> ::Oauth::RefreshToken?")
blocked << "client" unless [c,r].all? { check(_1,"client"," -> ::Oauth::Client?") }
blocked << "family" unless r.lines.grep(/def family_id: /).map(&:strip).sort == ["%a{pure} def family_id: () -> ::String?", "def family_id: () -> ::String"]
blocked << "refresh_audience" unless check(r,"audience"," -> ::String?")
blocked << "code_audience" unless check(c,"audience"," -> ::String?")
clock = ENV["TIME_ENTRY"] == "1"
readers = a.lines.grep(/def expires_at: /).map(&:strip).sort
blocked << "clock" unless readers == ["%a{pure} def expires_at: () -> ::ActiveSupport::TimeWithZone?", "def expires_at: () -> ::ActiveSupport::TimeWithZone"]
FileUtils.cp_r(base,out)
rows = []
{"AccessToken"=>["access_token",%w[access_token.rb:59 refresh_token.rb:87],
  {"refresh_token"=>["::Oauth::RefreshToken?",%w[association]],"audience"=>["::String?",%w[refresh_audience]]},
  %w[revocations_controller.rb:13],%w[callback access]],
 "RefreshToken"=>["refresh_token",%w[redemption.rb:46 redemption.rb:57 rotation.rb:32],
  {"client"=>["::Oauth::Client?",%w[client]],"family_id"=>["::String?",%w[family]],
   "audience"=>["::String?",%w[refresh_audience code_audience]]},
  %w[revocations_controller.rb:11 refresh_token.rb:53],%w[callback refresh forward]]}.each do |owner,(stem,sites,args,calls,deps)|
  src = sources.fetch(stem).dup
  if clock && stem == "access_token"
    args["expires_at"] = ["::Time | ::ActiveSupport::TimeWithZone",%w[clock access]]
  end
  plan = args.map { |key,(type,req)| ["generate!",key,type,req,sites] }
  plan << ["issued_to?","client","::Oauth::Client?",deps,calls]
  plan.each do |name,key,type,req,locations|
    singleton = name=="generate!"
    raise unless entries.fetch(["::Oauth::"+owner,singleton.to_s,name,key]) == type
    raise unless locations.all? { edges.fetch(_1)[2].to_s == name }
    req = req+["closed"]
    missing = req & blocked
    rows << [owner,name,key,type,locations,req,missing]
    next unless missing.empty?
    prefix = singleton ? "def self.generate!:" : "def issued_to?:"
    lines = src.lines.select { _1.strip.start_with?(prefix) }
    raise unless lines.one?
    from,to = singleton ? ["?#{key}: untyped","?#{key}: #{type.include?("|") ? "(#{type})" : type}"] : ["untyped client","#{type} client"]
    raise unless lines.first.include?(from)
    src.sub!(lines.first,lines.first.sub(from,to))
  end
  RBS::Parser.parse_signature(src)
  File.write("#{out}/oauth/#{stem}.rbs",src)
end
File.write(out+".json",JSON.pretty_generate({boot:,digest:,inputs:,edges:,rows:,blocked:,
  assumptions:["manual partition on frozen stable dispatch, no external callers or relation forwarding",
    "implicit self in exchange is AccessToken, rotation self.class RefreshToken",
    "omitted associations and audience default nil, fresh controller permits CLI nil",
    "other generate! owners DeviceGrant, AuthorizationCode, ApiToken excluded by receiver"],
  clock_rule:"default Duration#from_now yields Time or TimeWithZone, persisted subject reader intact after guard, normal Array#min selects a member",
  holds:%w[user scope]+(clock ? [] : ["expires_at"]),verified:false,rename:false}))
p blocked
