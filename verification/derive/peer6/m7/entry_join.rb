require "digest"
require "json"
require "open3"
require "rbs"
require_relative "check_branch_cover"
app,projection,out=ARGV
Dir.mkdir(out)
file="#{out}/scan.json"
system("ruby",File.join(__dir__,"default_scan.rb"),app,projection,file,exception:true)
raise unless Digest::SHA256.file(file).hexdigest=="fa28a0867f202d3640853897845e12edde55b3df60f6a26f8ed32eae99c2e87c"
pins={"current"=>"738f5d86e44477aa7930fd5abe04e3681b5d286f7f69c4075420e2e139c28593",
      "oauth/scoped"=>"27308822b1faade4f9d91ae333a53496ef9cc4d5fd04e87111f072ecb38b1053",
      "oauth/access_token"=>"697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef"}
pins.each{|p,h|raise p unless Digest::SHA256.file("#{app}/app/models/#{p}.rb").hexdigest==h}
contracts={
  "Current.user"=>[%w[::User nil],"current","CurrentAttributes user reset to nil or last write; session, access token, API token and external stores only User or nil"],
  "Oauth::Scoped::FULL"=>[%w[::String],"oauth/scoped","lexical lookup of unchanged String constant"],
  "EXPIRES_IN.from_now"=>[%w[::Time ::ActiveSupport::TimeWithZone],"oauth/access_token","1.hour is Duration; ordinary from_now and time zone configuration"],
  "nil"=>[%w[nil],"literal","ordinary nil literal"]
}
ledger={}
JSON.parse(File.read(file)).each do |e,status,sha|
  next if status=="literal_at_entry"
  _,span,key,_,expr,(id,ty)=e
  branch,src,contract=contracts.fetch(expr)
  input=atoms(RBS::Parser.parse_type(ty))
  bound=id==651 ? %w[::String nil] : input
  ledger[id]={supplied:input,fallback:branch,entry:bound,
    requires:["binding:#{sha}:#{span.join(':')}:#{key.join('/')}", "supplied:#{id}:#{ty}",
              "lookup:#{pins.fetch(src,src)}",contract]}
end
raise unless ledger.keys.sort==[123,160,162,164,176,178,468,626,651]
live=ledger.values.flat_map{|c|c[:requires]}.uniq
good=ledger.values.map{|c|[live,c]}
bad=ledger.values.flat_map do |c|
  c[:requires].map{|k|[live-[k],c]} +
    c[:entry].map{|k|[live,c.merge(entry:c[:entry]-[k])]}+
    [[live,c.merge(entry:c[:entry]+["untyped"])]]
end
cases="#{out}/cases.json"
File.write(cases,JSON.generate(good+bad))
File.write("#{out}/ledger.json",JSON.pretty_generate(ledger))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"EntryJoin.lean"),cases)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*good.size+[false]*bad.size
p [good.size,bad.size,live.size]
