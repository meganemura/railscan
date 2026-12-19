require "json"
require "rbs"
require "digest"
root,out=ARGV
hold=ENV["HOLD"]
rows=[]
{"story"=>["5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa",
  [["is_unavailable=","nil","(::Time | ::ActiveSupport::TimeWithZone | nil)",%w[clock standard_zone]],
   ["title=","untyped","::String",%w[string_receiver normal_gsub]]]],
 "domain"=>["f6883dd14f4c79789108c12fa137520cca5ae58b96e6d5e1f78e3c70f2855829",
  [["selector=","untyped","::String",%w[strip_string generated_super no_prepend]]]]}.each do |model,(pin,targets)|
  raise unless Digest::SHA256.file("#{root}/app/models/#{model}.rb").hexdigest==pin
  file="sig/sigfactory/#{model}.rbs"
  sig=File.read("#{out}/#{file}")
  targets.each do |name,before,after,deps|
    deps+=%w[normal_exit stable_lookup ordinary_entries]
    active=!deps.include?(hold)
    orig=File.readlines("#{root}/#{file}").select{|l|l.include?(" def #{name}:") && l.rstrip.end_with?("-> #{before}")}
    raise name unless orig.one?
    replacement=orig.first.chomp.delete_suffix(before)+after+"\n"
    raise name unless [orig.first,replacement].one?{|v|sig.scan(v).one?}
    sig=sig.sub(orig.first,replacement) if active
    sig=sig.sub(replacement,orig.first) unless active
    rows<<{model:,pin:,name:,before:,after:,deps:,active:}
  end
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}.new",sig)
  File.rename("#{out}/#{file}.new","#{out}/#{file}")
end
File.write("#{out}/assignment-proof.json",JSON.pretty_generate({rows:,hold:,verified:false}))
