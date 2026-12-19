require "json"
base,first,control,trial,final,held=ARGV
raise unless system("diff","-qr",base,control) && system("diff","-qr",first,held)
facts=JSON.parse(File.read(first+".json"))
raise unless facts["edges"].map{|r|r[1]}.tally=={"result"=>7,"guard"=>5,"fixture"=>13}
proof=JSON.parse(File.read(final+".json"))
raise unless proof["spans"].size==5 && proof["edges"].size==13
raise unless proof["edges"].select{|file,*|file.start_with?("test/")}.all?{|e|e.last==%w[call_node constant_path_node]}
read=->(dir,stem){File.readlines(dir+"/oauth/"+stem+".rbs").find{|s|s.start_with?("  def self.generate!:")}}
raise unless read.call(final,"refresh_token")==read.call(trial,"refresh_token")
raise unless read.call(final,"access_token")==read.call(trial,"access_token").sub("scope: ::String?","scope: untyped")
raise unless read.call(final,"refresh_token").include?("user: ::User?, scope: ::String,")
# A shared name alone cannot select a producer.
a=Class.new{def value = "ok"}
b=Class.new{def value = nil}
raise unless [a,b].map{|k|k.new.value.class}==[String,NilClass]
