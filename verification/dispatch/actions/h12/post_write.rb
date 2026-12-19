require "json"
require "prism"
require "digest"
out=ARGV.fetch(0)
data=JSON.parse(File.read("#{out}/json-flow.json"))
path="app/models/hotspot_doc.rb"
src=File.read("#{out}/#{path}")
raise unless Digest::SHA256.hexdigest(src)==data["pins"].fetch("hotspot_doc")
method=Prism.parse(src).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:recalculate}
_,assign,consumer,_=method.body.body
raise unless assign.name==:matched_terms= && assign.receiver.slice=="self" && assign.arguments.arguments.first.name==:to_h
read=consumer.arguments.arguments.first.receiver.receiver
raise unless read.slice=="matched_terms" && consumer.slice=="self.logit = matched_terms.values.sum(0.0)"
needs=%w[standard_json_writer ordinary_read no_reentry same_receiver no_write_between]
active=data.fetch("rows").any?{|r|r["name"]=="matched_terms" && r["active"]} && (needs & data["held"]).empty?
entry=[read.location.start_offset,read.slice,"nonnull:::HotspotDoc"].join("\t")
File.write("#{out}/postwrite.tsv",active ? path+"\n"+entry+"\n\n"+src : "")
File.write("#{out}/postwrite-proof.json",JSON.pretty_generate({data:,needs:,active:,entry:,write:assign.location.start_line,verified:false}))
