require "rbs"
require "json"
require "digest"
root,probe,out=ARGV
m=JSON.parse(File.read(probe))
raise unless m["results"].include?([42,"42"]) && m["results"].include?([false,"f"])
model="app/models/domain.rb"
pin=Digest::SHA256.file("#{root}/#{model}").hexdigest
raise unless pin=="f6883dd14f4c79789108c12fa137520cca5ae58b96e6d5e1f78e3c70f2855829"
file="sig/sigfactory/domain.rbs"
sig=File.read("#{root}/#{file}")
deps=%w[generated_writer no_override standard_attribute_set regular_column stable_lookup]
hold=ENV["HOLD"]
active=m.fetch("guard")=="active" && !deps.include?(hold)
from="def replacement=: (::String?) -> ::String?"
raise unless sig.scan(from).one?
if active
  sig=sig.sub(from,from+"\n                    | [V < (nil | bool | ::String | ::Integer | ::Float | ::ActionDispatch::Http::UploadedFile)] (V) -> V")
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/writer.json",JSON.pretty_generate({m:,pin:,model:,active:,deps:,hold:,verified:false}))
