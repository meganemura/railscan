require "json"
require "digest"
require "rbs"
require "fileutils"
require "tmpdir"
# Explicit initial states. An absent historical producer is not a negative fact.
module HistoryPaths
  def self.solve(empty: [], lost: [])
    raise unless (empty-%w[qr rotation]).empty?
    seeds={helper:["String"],literal:["String"],generator:["String"],absent:["nil"],
           prior_qr:empty.include?("qr") ? [] : ["unknown"],
           prior_rotation:empty.include?("rotation") ? [] : ["unknown"]}
    edges=[
      [:helper,:init,"template"],[:literal,:init,"test"],[:prior_qr,:verified,"qr_history"],
      [:init,:url,"initialize"],[:url,:signed,"sign"],[:signed,:verified,"roundtrip"],
      [:verified,:init,"factory"],[:generator,:fresh,"tap"],[:fresh,:stored,"rotate"],
      [:prior_rotation,:stored,"rotation_history"],[:stored,:retry,"deserialize"],
      [:absent,:retry,"missing"],[:retry,:assigned,"setter"]
    ]
    state=Hash.new{|h,k|h[k]=[]}.merge(seeds)
    loop do
      changed=false
      edges.each do |from,to,dep|
        incoming=lost.include?(dep) ? ["unknown"] : state[from]
        merged=state[to]|incoming
        next if merged==state[to]
        state[to]=merged
        changed=true
      end
      break unless changed
    end
    {empty:,lost:,edges:,state:,init:state[:init]==["String"],reader:state[:url]==["String"],
     retry:state[:retry].sort==%w[String nil]}
  end
end
if __FILE__==$0
  root,full,base,out=ARGV
  files=%w[app/models/qr_code_link.rb app/models/oauth/refresh_token.rb app/models/oauth/refresh_token/rotation.rb
           test/models/qr_code_link_test.rb test/controllers/oauth/tokens_controller_test.rb]
  bytes=files.map{|path|File.binread(File.join(root,path))}
  raise unless Digest::SHA256.hexdigest(bytes.join)=="4fb0a06b37d76ad7bc4365826327aba6d549d9d693afbf865ef20d8f6b1622ca"
  pins=files.zip(bytes.map{|s|Digest::SHA256.hexdigest(s)}).to_h
  qr=File.read(base+"/qr_code_link.rbs")
  rotation=File.read(base+"/oauth/refresh_token/rotation.rbs")
  raise unless Digest::SHA256.hexdigest(qr)=="74ad868d699f6b77caa0dfcd782e798bfb7991cc6cb259f306e7de0b566a0497"
  raise unless Digest::SHA256.hexdigest(rotation)=="a5d038beb5db36fd795351d09b318290e85702604805b5c79f8c35ee3578a20a"
  raise unless File.read(base+"/oauth/token_generator.rbs").include?("def refresh_token: () ?{ (?) -> untyped } -> ::String")
  scan=Dir.mktmpdir do |tmp|
    Dir.mkdir(tmp+"/input")
    %w[qr_code_link _route_helpers api_token invitations_helper].each{|f|FileUtils.cp(base+"/"+f+".rbs",tmp+"/input")}
    system({"HISTORY"=>nil,"REVOKE"=>nil},RbConfig.ruby,__dir__+"/wb_template_entries.rb",root,full,tmp+"/input",tmp+"/scan",exception:true)
    JSON.parse(File.read(tmp+"/scan.json"))
  end
  raise unless scan["blocked"]==["payload"]
  modes=[[],%w[qr],%w[rotation],%w[qr rotation]].map{|e|HistoryPaths.solve(empty:e)}
  File.write(out+".json",JSON.pretty_generate({modes:,pins:,scan:,verified:false,rename:false,
    requires:["standard serializer preserves string type and invalid input unwinds or yields nil for retry",
    "isolated writer domains and no foreign, reflective or implicit deserialization entries",
    "ordinary constructor, no allocate bypass or later ivar replacement",
    "rotation receives only freshly generated successors, no intervening mutation or overriding callbacks"]}))
  modes.each_with_index do |m,i|
    q=qr.dup
    r=rotation.dup
    q.sub!("untyped url","::String url") if m[:init]
    q.sub!(/(def url: .* -> )untyped$/){$1+"::String"} if m[:reader]
    r.sub!(/(def decrypted_successor_raw_token: .* -> )untyped$/){$1+"::String?"} if m[:retry]
    [q,r].each{|s|RBS::Parser.parse_signature(s)}
    File.write("#{out}.#{i}.qr",q)
    File.write("#{out}.#{i}.rotation",r)
  end
end
