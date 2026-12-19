require "digest"
require "json"
require "rbs"
base,out=ARGV
Dir.mkdir(out)
rules={
  "message_verifier"=>["generate","6a49ad4360809aa602a64f55dff6429791b8a6f8f6bcf8fa8624c9b948c1e8cd"],
  "message_encryptor"=>["encrypt_and_sign","b0313f3e628038128012659d04505a7d9cb81f95d6b8b0adf908e7e841b9228f"]
}
hold=ENV.fetch("HOLD","").split(",")
rules.each do |name,(meth,sha)|
  path=name+".rbs"
  src=File.read(File.join(base,path))
  raise unless Digest::SHA256.hexdigest(src)==sha
  unless hold.include?(meth)
    pattern=/^  def #{meth}: .* -> untyped$/
    raise unless src.scan(pattern).one?
    src.sub!(pattern){|line|line.sub(/untyped$/,"::String")}
  end
  RBS::Parser.parse_signature(src)
  File.write(File.join(out,path),src)
end
File.write(out+".json",JSON.generate({rules:,hold:,normal:"::String",requires:["standard ActiveSupport public API",
 "ordinary dispatch and message codec"],unknown:["payload type after restoration","historical writers"],
 verified:false,rename:false}))
