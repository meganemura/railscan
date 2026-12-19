require "json"
require "digest"
require "tmpdir"
require "rbs"
root,base,gem_source,ledger,left,right,out=ARGV
proof=JSON.parse(File.read(ledger))
raise "missing producer" unless proof.fetch("missing").empty?
Dir.mktmpdir do |dir|
  raise unless system({"HOLD"=>""},RbConfig.ruby,File.join(__dir__,"wb_last_exit.rb"),root,base,gem_source,dir+"/exit")
  raise "stale proof" unless proof==JSON.parse(File.read(dir+"/exit"))
end
file,line=proof.fetch("site")
reports=[left,right].map do |path|
  rows=JSON.parse(File.read(path)).fetch("files").select{|r|r["path"]==file && r["kind"]=="ruby"}
  raise unless rows.one? && rows.first["status"]=="typed"
  rows.first.fetch("calls")
end
hold=ENV.fetch("HOLD","").split(",")
evidence={}
{"public_addresses"=>[line-2,"untyped"],"download_from"=>[line+1,"::String"]}.each do |name,(position,type)|
  matches=reports.map do |calls|
    hit=calls.select{|c|c["method_name"]==name && c.dig("start","line")==position}
    next unless hit.one?
    c=hit.first
    next unless c["kind"]=="typed" && c["method_decls"]==["::Oauth::ClientMetadataDocument#"+name] && c["return_type"]==type
    c.values_at("start","end")
  end
  hold<<name unless matches.first && matches.uniq.one?
  evidence[name]=matches
end
# Proving the producer type does not require proving loop completion.
producer=%w[producer public_addresses lookup]
terminal=producer+proof.fetch("requires").keys+%w[download_from]
available=hold.intersection(producer).empty?
complete=hold.intersection(terminal).empty? && !proof["may_complete_each"]
src=File.read(base+"/oauth/client_metadata_document.rbs")
before=src.lines.find{|s|s.include?("def public_addresses:")} or raise
candidate=before.sub("} -> untyped","} -> ::Array[::String]")
raise if candidate==before
RBS::Parser.parse_signature(src.sub(before,candidate))
File.write(out,JSON.pretty_generate({reports:[left,right].map{|p|Digest::SHA256.file(p).hexdigest},
 proof:Digest::SHA256.file(ledger).hexdigest,spans:evidence,held:hold,
 candidate:available ? candidate.strip : nil,element:available ? "::String" : nil,
 normal_method_result:complete ? proof.fetch("normal_result") : nil,
 may_complete_each:!complete,requires:proof["requires"].merge("lookup"=>"stable standard methods at pinned sites"),
 checker_compatible:false,verified:false,rename:false}))
