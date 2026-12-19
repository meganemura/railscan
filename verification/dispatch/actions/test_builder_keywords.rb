require "json"
require "active_support/core_ext/hash/reverse_merge"
ledger,*reports=ARGV
raise unless JSON.parse(File.read(ledger)).fetch("held")==["model"]
def forward(**options)
  yield(**options)
end
def consume(value:nil,**options)
  before=options.delete(:data)
  bucket=before || {}
  bucket.reverse_merge!(uploads_url:"generated")
  [before,options,bucket]
end
keys={toolbar:"x",required:true,autofocus:true,class:"x"}
before,rest,bucket=forward(**keys){|**kw|consume(**kw)}
raise unless before.nil? && rest==keys && bucket=={uploads_url:"generated"}
external={uploads_url:"prior"}
before,_,bucket=forward(**keys,data:external){|**kw|consume(**kw)}
raise unless before.equal?(external) && bucket[:uploads_url]=="prior"
raise unless reports.size==2
reports.each do |r|
  files=JSON.parse(File.read(r)).fetch("files").select{|f|f["path"]=="lib/rails_ext/action_text_tag_helper.rb"}
  raise unless files.one? && files.first["status"]=="typed"
  sites=files.first.fetch("calls").select{|c|c["method_name"]=="delete" && c["start"]["line"]==7}
  raise unless sites.one? && sites.first.values_at("method_decls","return_type")==[["::Hash#delete"],"nil"]
end
