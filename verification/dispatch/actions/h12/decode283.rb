require "json"
require "prism"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
path="app/models/story.rb"
extras="tmp/ix136/extras/html_encoder.rb"
sha=Digest::SHA256.file(extras).hexdigest
raise unless sha=="73b0718238aead354788492eaa56f48e824ed2c65ff79621624e5cf1fc4599a9"
raise unless sources.fetch(path)==File.read("tmp/ix136/#{path}")
node=Prism.parse(sources.fetch(path)).value.breadth_first_search{|d|Prism::DefNode===d && d.name==:description_or_story_text}
raise unless node.body.body.last.slice=="HtmlEncoder.decode(s.to_s)"
raise if node.breadth_first_search{|n|Prism::ReturnNode===n}
file=JSON.parse(File.read("#{root}/verify282.json")).fetch("files").find{|f|f["path"]==path}
site=file["calls"].select{|c|c["start"]["line"]==602 && c["method_name"]=="decode"}
raise unless site.one? && site.first["method_decls"]==["::HtmlEncoder.decode"]
callee=%w[standard_cgi compatibility_rescue stable_lookup]
caller=callee+%w[string_or_nil_fields string_conversion ordinary_control closed_decode_entries]
entries=sources.flat_map do |file,text|
  text.lines.each_with_index.filter_map{|line,i|[file,i+1] if line.include?("HtmlEncoder.decode")}
end
raise unless entries==[[path,602]]
html=File.read("tmp/pre283-html_encoder.rbs")
story=File.read("tmp/pre283-story.rbs")
old="def self.decode: (untyped encoded_string) ?{ (?) -> untyped } -> untyped"
raise unless html.scan(old).one?
html.sub!(old,old.sub("untyped encoded_string","::String encoded_string").sub(/untyped$/,"::String")) unless held.intersect?(caller)
old="def description_or_story_text: (?untyped chars) ?{ (?) -> untyped } -> untyped"
raise unless story.scan(old).one?
story.sub!(old,old.sub(/untyped$/,"::String")) unless held.intersect?(caller)
File.write("#{root}/sig/sigfactory/html_encoder.rbs",html)
File.write("#{root}/sig/sigfactory/story.rbs",story)
File.write("#{root}/decode283-proof.json",JSON.pretty_generate({pins:,extras_sha:sha,site:,entries:,callee:,caller:,held:,normal:["CGI.unescape_html returns String","compatibility rescue returns input String"],exceptional:["nil.gsub","invalid chars","other decoding failure"]}))
