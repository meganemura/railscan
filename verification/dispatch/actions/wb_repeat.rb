require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
# Frozen research replay. The source revision binds the reviewed call paths.
rules={
  "repeat"=>["account.rbs","allows_outside_app?", "untyped client","::Oauth::Client client",
    {"trusts_controller.rb:12"=>"find, normal distrust",
     "authorizations_controller.rb:74"=>"resolve, safe navigation truthy",
     "tokens_controller.rb:39"=>"recognized client, truthy ivar",
     "account.rb:40"=>"holding_access preserves model through find_each",
     "access_token.rb:56"=>"truthy association, same nonnil target through Current.account"}],
  "halt"=>["oauth/authorization_code.rbs","generate!", "client: untyped","client: ::Oauth::Client",
    {"authorizations_controller.rb:31"=>"set_client runs, failed safe navigation renders, performed response halts action"}]
}
ledger={}
FileUtils.cp_r(base,out)
rules.each do |key,(file,name,from,to,guards)|
  sites=paths.select { |p| p.start_with?("app/") && p.end_with?(".rb") }.flat_map do |p|
    tree=Prism.parse_file(File.join(root,p))
    raise unless tree.success?
    queue=[tree.value]
    found=[]
    until queue.empty?
      n=queue.pop
      queue.concat(n.compact_child_nodes)
      next unless n.is_a?(Prism::CallNode) && n.name.to_s==name
      next if key=="halt" && n.receiver&.slice!="Oauth::AuthorizationCode"
      found << "#{p}:#{n.message_loc.start_line}"
    end
    found
  end
  raise sites.inspect unless sites.map { |s| File.basename(s) }.sort==guards.keys.sort
  target=File.join(out,file)
  input=File.read(target)
  rows=input.lines.select { |l| l.include?("def #{key=="halt" ? "self." : ""}#{name}:") }
  raise unless rows.one? && rows.first.include?(from)
  ledger[key]={boot:boot, sites:sites, guards:guards, receiver:"Oauth::Client",
    assumes:["closed app entries, ordinary dispatch and callbacks", "scalar keys, resolve returns Client or nil",
             "no intervening receiver/ivar mutation or reload"],
    invalidate:"recheck entry set, lookup prefix, callback order, effects, schema and boot on change",
    unknown:hold.include?(key) ? "guard withdrawn" : nil, verified:false, rename:false}
  next if hold.include?(key)
  updated=input.sub(rows.first){rows.first.sub(from,to)}
  RBS::Parser.parse_signature(updated)
  File.write(target,updated)
end
File.write(out+".json",JSON.pretty_generate(ledger))
