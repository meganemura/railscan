require "json"
require "rbs"
require "digest"
root,manifest,out=ARGV
sites=JSON.parse(File.read(manifest))
groups=sites["rows"].reject{|r|r[4]}.group_by(&:first)
deps=%w[default_parser no_date_coercion no_custom_values standard_permit fresh_output no_escape stable_lookup standard_scalar_filter]
hold=ENV["HOLD"]
proof=groups.map do |path,reads|
  source=File.read("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(source)==sites.fetch("pins").fetch(path)
  helper=reads.first[3].split("[").first
  patterns=source.scan(/def #{helper}\n    params\.require\(:\w+\)\.permit\((:[a-z_]+(?:, :[a-z_]+)*)\)\n  end/)
  raise unless patterns.one?
  keys=patterns.first.first.split(", ")
  raise unless reads.all?{|r|keys.any?{|key|r[3]=="#{helper}[#{key}]"}}
  file=path.sub("app/controllers","sig/sigfactory").sub(/\.rb$/,".rbs")
  sig=File.read("#{root}/#{file}")
  label="::_"+File.basename(file,".rbs").split("_").map(&:capitalize).join+"Scalar"
  orig=sig.lines.select{|l|l.include?("private def #{helper}:")}
  raise unless orig.one?
  active=!deps.include?(hold) && hold!=path
  if active
    sig=sig.sub(orig.first,orig.first.sub("(::ActionController::Parameters","(::ActionController::Parameters & #{label}"))
    sig+="\ninterface #{label}\n  def `[]`: (#{keys.join(" | ")}) -> (nil | bool | ::String | ::Integer | ::Float | ::ActionDispatch::Http::UploadedFile)\nend\n"
  end
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}.new",sig)
  File.rename("#{out}/#{file}.new","#{out}/#{file}")
  {path:,helper:,reads:,keys:,active:}
end
File.write("#{out}/permit-proof.json",JSON.pretty_generate({proof:,deps:,hold:,verified:false}))
