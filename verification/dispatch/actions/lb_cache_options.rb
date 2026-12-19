# Frozen-input experiment. Publish no declarations outside the scratch output.
require "sigfactory"
require "sigfactory/scarp_project"
require "digest"
require "rbs"
include Sigfactory
root,out=ARGV
raise if File.identical?(root,out)
held=ENV.fetch("HOLD","").split(",")
pins={
 "controllers/stories_controller"=>"cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd",
 "controllers/topics_controller"=>"606d9130a1b69fc4c84a714c3f2b33241899c8a9efe2c9615a85a18bd1cc50ef",
 "helpers/interval_helper"=>"908cb64989a9980ca23897f2ab76e73fc9e1f8402244f79c34e4231f1d769f5f"
}
pins.each{|path,h|raise unless Digest::SHA256.file("#{root}/app/#{path}.rb").hexdigest==h}
files=JSON.parse(File.read("#{root}/base.json"))["files"].select{|f|f["kind"]=="ruby"}
raise unless files.all?{|f|f["status"]=="typed" && f["unchecked"]==[]}
sources=Dir.glob("app/**/*.rb",base:root)
raise unless sources.sort==files.map{|f|f["path"]}.sort
raise unless sources.sum{|s|File.read("#{root}/#{s}").scan(/\bget_from_cache\b/).size}==15
calls=files.flat_map{|f|ScarpProject.calls_from(f)}
sites=calls.select{|c|c.name=="get_from_cache"}
raise unless sites.size==13
normal="{ param: ::String, dur: ::Integer, intv: ::String, human: ::String, placeholder: false }"
fallback=normal.sub("false","true")
deps=%w[core interval_constants]
proof={}
emit=lambda do |file,from,to,needs,edges|
  path="sig/sigfactory/#{file}.rbs"
  original=File.read("#{root}/#{path}")
  raise unless original.scan(from).size==1
  active=(needs & held).empty?
  data=active ? original.sub(from,to) : original
  RBS::Parser.parse_signature(data)
  temp="#{out}/#{path}.new"
  File.write(temp,data)
  File.rename(temp,"#{out}/#{path}")
  proof[file]={needs:,active:,edges:,to:}
end
emit.call("interval_helper","def time_interval: (untyped param) ?{ (?) -> untyped } -> untyped",
 "def time_interval: (untyped param) ?{ (?) -> untyped } -> (#{normal} | #{fallback})",deps,
 %w[nonmatch nonpositive missing_key success])
{"Stories"=>[29,85,102,124,144],"Topics"=>[13,27,38,80,110,132,160,191]}.each do |owner,lines|
  file="#{owner.downcase}_controller"
  edges=sites.select{|c|c.path=="app/controllers/#{file}.rb"}
  raise unless edges.map(&:line).sort==lines
  needs=%W[entries lookup #{file} checker] + (owner=="Stories" ? ["user_domain"] : deps+%w[string_params])
  needs << "guard" if ENV["NARROW"] && owner=="Topics"
  records=edges.map do |c|
    raise unless c.kind=="typed" && c.reached==["::#{owner}Controller#get_from_cache"] &&
      !c.receiver && !c.spread && c.arguments.empty? && !c.keywords.empty?
    fields=c.keywords.map do |key,t|
      if t=="untyped"
        t={"user"=>"(::User | nil)", "categories"=>"::String", "tags"=>"::String", "length"=>normal}.fetch(key)
      end
      "#{key}: #{t}"
    end
    "{ #{fields.join(", ")} }"
  end
  domain=owner=="Stories" ? "bool | ::String | ::User | nil" : "bool | ::String | #{normal} | #{fallback}"
  options=ENV["NARROW"] ? records.uniq.join(" | ") : "::Hash[::Symbol, (#{domain})]"
  emit.call(file,"(?untyped opts)","(?#{options} opts)",needs,
    edges.zip(records).map{|c,r|[c.path,c.line,c.reached,c.keywords,r]})
end
p [calls.size,proof.select{|_,v|v[:active]}.keys]
File.write("#{out}/proof.json",JSON.pretty_generate({pins:,proof:,verified:false,rename:false}))
