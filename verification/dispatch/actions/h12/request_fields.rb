require "json"
require "digest"
require "rbs"
manifest,out=ARGV
data=JSON.parse(File.read(manifest))
data["pins"].each{|path,h|raise path unless Digest::SHA256.file("#{out}/#{path}").hexdigest==h}
rows=data["rows"].select{|r|r[4]}
groups=rows.group_by{|r|r[3]}
held=ENV.fetch("HOLD","").split(",")
deps=%w[standard_parser no_external_params no_parameter_injection stable_dispatch ordinary_upload no_instrumentation]
keys=groups.filter_map do |expr,sites|
  next unless expr =~ /\Aparams\[(:\w+)\]\z/
  key=$1
  next unless sites.all?{|r|%w[blank? present? to_s if_node nil? inspect == !=].include?(r.last)}
  key if (held & (deps+[key])).empty?
end
sig=File.read("#{out}/params-base.rbs")
extra=""
unless keys.empty?
  extra=<<~RBS
    type request_value = nil | bool | ::String | ::Integer | ::Float | ::ActionDispatch::Http::UploadedFile | ::ActionController::Parameters | ::Array[request_value]
    interface _RequestFields
      def `[]`: (#{keys.join(" | ")}) -> request_value
        | (untyped) -> untyped
    end
  RBS
  orig="def params: () -> ::ActionController::Parameters"
  raise unless sig.scan(orig).one?
  sig=sig.sub(orig,"def params: () -> (::ActionController::Parameters & ::_RequestFields)")
end
RBS::Parser.parse_signature(extra+sig)
File.write("#{out}/request-proof.json",JSON.pretty_generate({data:,keys:,deps:,held:,verified:false}))
File.write("#{out}/sig/request.rbs",extra)
File.write("#{out}/sig/sigfactory/action_controller/strong_parameters.rbs",sig)
p keys
