require "digest"
require "json"
require "rbs"
base,out=ARGV
held=ENV.fetch("HOLD","").split(",")
rows=[
  ["message","44509518f438ac0405553235fc09691b4f0a088a60e92d70772a60122ba82685","recipient_username=","(untyped username)","(::String username)","(::String | ::ActiveModel::Error)",%w[standard_errors_add identity_assignment]],
  ["story","5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa","url=","(untyped u)","(untyped u)","(::Origin | nil)",%w[normal_super stable_domain_helper]]
].map do |model,pin,name,args,newargs,type,needs|
  raise unless Digest::SHA256.file("#{out}/app/models/#{model}.rb").hexdigest==pin
  needs+=%w[stable_dispatch closed_overrides ordinary_control]
  active=(needs&held).empty?
  path="sig/sigfactory/#{model}.rbs"
  sig=File.read("#{base}/#{path}")
  old="def #{name}: #{args} ?{ (?) -> untyped } -> untyped"
  raise unless sig.scan(old).one?
  raise if model=="story" && !sig.include?("def set_domain_and_origin: (untyped domain_name) ?{ (?) -> untyped } -> (::Origin | nil)")
  new_decl="def #{name}: #{newargs} ?{ (?) -> untyped } -> #{type}"
  new_decl+="\n    | #{args} ?{ (?) -> untyped } -> untyped" if model=="message"
  sig=sig.sub(old,new_decl) if active
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{path}",sig)
  {model:,pin:,name:,needs:,active:,type:}
end
File.write("#{out}/setter-proof.json",JSON.pretty_generate({rows:,held:,verified:false}))
