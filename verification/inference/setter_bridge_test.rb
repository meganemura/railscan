# frozen_string_literal: true
require_relative "setter_bridge"
source = "class Post\n  def rendered = Renderer.html\n  def body=(text)\n    self.html = rendered\n  end\nend\n"
path = "app/models/post.rb"
digest = Digest::SHA256.hexdigest(source)
row = lambda do |line,start,finish,name,target|
  {"site"=>[path,digest,{"line"=>line,"column"=>start},{"line"=>line,"column"=>finish},name],
   "dependencies"=>["body:#{target}"],"hold"=>[],"candidates"=>[target]}
end
edge = row.call(2,17,30,"html","::Renderer.html")
hit = row.call(4,16,24,"rendered","::Post#rendered")
key = ["::Post",false,"rendered"]
plan = {"parent"=>["::Renderer",true,"html"],"key"=>key,"active"=>true,"ids"=>[key.join("/"),"dependency"],"edge"=>edge}
plans = {"boot"=>"fixture","plans"=>[plan]}
ledger = {"boot"=>"fixture","rows"=>[edge,hit]}
solve = ->(src=source,id=nil) { SetterBridge.derive(src,path,plans,ledger,"fixture",revoke:id) }
raise unless solve.call.first.fetch(:type) == "::String"
raise unless solve.call(source,"dependency").empty? && solve.call(source+"\n").empty?
hit["hold"] << "unknown"
raise unless solve.call.empty?
hit["hold"].clear
plan["active"] = false
raise unless solve.call.empty?
plan["active"] = true
ledger["boot"] = "other"
raise unless solve.call.empty?
ledger["boot"] = "fixture"
%w[unknown reload boot body:::Post#rendered body:::Renderer.html].each do |event|
  raise unless solve.call(source,event).empty?
end
localized = source.sub("self.html",'"文"; self.html')
[edge,hit].each { _1["site"][1] = Digest::SHA256.hexdigest(localized) }
[2,3].each { hit["site"][_1]["column"] += '"文"; '.length }
raise unless solve.call(localized).empty?
[2,3].each { hit["site"][_1]["column"] += 2 }
raise unless solve.call(localized).one?
edge["hold"] << "receiver open"
raise unless solve.call(localized).empty?

require_relative "setter_audit"
require "tmpdir"
require "fileutils"
edge["hold"].clear
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,File.dirname(path)))
  File.write(File.join(root,path),localized)
  header = "owner\tsingleton\tname\tslot\ttype\tplace\n"
  row_text = "::Post\tfalse\tbody=\treturn\tuntyped\tpost.rbs:4\n"
  audit = lambda do |rows|
    receipt = {"boot"=>"fixture","table"=>Digest::SHA256.hexdigest(header+rows),"slots"=>rows.lines.size}
    SetterAudit.run(root,header+rows,plans,ledger,"fixture",manifest:receipt)
  end
  raise unless SetterAudit.run(root,header+row_text,plans,ledger,"fixture")[:counts] == {"unbound_table"=>1}
  raise unless audit.call(row_text)[:counts] == {"candidate"=>1}
  raise unless audit.call(row_text*2)[:counts] == {"ambiguous"=>2}
  raise unless audit.call(row_text.sub("untyped","::String"))[:counts] == {"duplicate"=>1}
  raise unless audit.call(row_text.sub("untyped","::Symbol"))[:counts] == {"conflict"=>1}
  File.write(File.join(root,path),source)
  raise unless audit.call(row_text)[:holds] == [[:source_mismatch,path]]
  File.write(File.join(root,path),localized)
  ledger["boot"] = "different"
  raise unless audit.call(row_text)[:holds] == [:boot_mismatch]
  raise unless audit.call(row_text)[:counts] == {"no_evidence"=>1}
end
