require "json"
require "digest"
require "rbs"
proof,input,output=ARGV
data=JSON.parse(File.read(proof))
raise unless Digest::SHA256.file(input).hexdigest=="a5d038beb5db36fd795351d09b318290e85702604805b5c79f8c35ee3578a20a"
text=File.read(input)
active=Digest::SHA256.file(proof).hexdigest=="ace7640da2af3894021528a005b51ed00b90a9ed27706fabd18204092f9b27cb"
if active
  raise unless data["fresh"]=="::String" && data["restored"].nil?
  raise unless text.sub!("(::Oauth::RefreshToken successor)","((::Oauth::RefreshToken & ::_FreshReader) successor)")
  text<<"\ninterface ::_FreshReader\n  def raw_token: () -> ::String\nend\n"
end
RBS::Parser.parse_signature(text)
File.write(output,text)
File.write(output+".json",JSON.pretty_generate({active:,reason:active ? nil : "lost premise or changed proof",
  projection:"::_FreshReader#raw_token",original:data.fetch("expected")[4],site:data.fetch("positions")[4],
  verified:false,rename:false}))
