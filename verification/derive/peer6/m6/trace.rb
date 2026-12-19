require "json"
require "digest"
require "open3"
root,evidence,out=ARGV
schema=File.read("#{root}/db/schema.rb")
raise unless Digest::SHA256.hexdigest(schema)=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
rows=JSON.parse(File.read(evidence)).select { JSON.parse(_1["id"])[0].last=="to_param" }
raise unless rows.size==10 && rows.map { _1["key"] }.uniq.size==10
by_key={}
live=rows.select do |r|
  owner=JSON.parse(r.fetch("id")).first.first
  table=case owner
  when "::Category" then "categories"
  when "::Story" then "stories"
  when "::ModMail" then "mod_mails"
  else owner.delete_prefix("::").downcase+"s"
  end
  field=r.fetch("premise")
  raise unless r["key"].split(":")[-2]==field && r["signature"]=="() -> (::String | nil)"
  body=schema.scan(/^  create_table "#{table}".*?^  end/m)
  raise table unless body.one?
  line=body.first.lines.grep(/^    t.string "#{field}"[ ,\n]/)
  raise table unless line.one?
  nn=line.first.include?("null: false")
  by_key[r["key"]]={slot:r["slot"],owner:owner,table:table,column:field,ddl:line.first.strip,nn:nn}
  nn
end
raise unless live.size==9 && by_key.values.reject { _1[:nn] }.map { _1[:owner] }==["::User"]
File.write(out+".json",JSON.generate(live))
log,ok=Open3.capture2e({"TRACE_INPUT"=>out+".json"},"lean","#{__dir__}/TraceRead.lean")
raise log unless ok.success?
results=JSON.parse(log.lines.last).to_h
raise unless results.keys==live.map { _1["key"] } && results.values.all? { _1==[true,true,false,false,true,true,false,true,false,true,true] }
by_key.each { |k,v| v[:string_only]=results[k] }
File.write(out+"-report.json",JSON.pretty_generate({initial:"known nonnil",events:%w[none other_nil self_nil self_nil_failed_save self_nil_reload self_nil_text maybe_nil maybe_text maybe_nil_maybe_text maybe_nil_self_text maybe_nil_reload],rows:by_key,verified_product:[]}))
p [rows.size,live.size,results.values.transpose.map { _1.count(true) }]
