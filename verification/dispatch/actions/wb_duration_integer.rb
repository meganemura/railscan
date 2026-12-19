require "digest"
require "json"
input,source,out=ARGV
pins={input=>"401600e3d93513e0a9b1c64fd2bc279cda0f01f9ca2fb03c4c3a52c870db4a7b",
      source=>"b0eef0b0eecdf138f72eaa45567bf223a3d6972ce047c66306c810aba5d0b30b"}
pins.each{|p,h| raise p unless Digest::SHA256.file(p).hexdigest==h}
File.write(out,File.read(input).sub(/^class ::ActiveSupport::Duration$/){|line|line+"\n  def to_i: () -> ::Integer"})
File.write(out+".json",JSON.generate({pins:pins,owner:"::ActiveSupport::Duration",method:"to_i",normal:"::Integer",
  requires:["stable lookup","all reachable @value objects have standard numeric to_i"],verified:false,rename:false}))
