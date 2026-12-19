require "rbs"
require "digest"
require "json"
base,out=ARGV
proof=JSON.parse(File.read("#{out}/reader-proof.json"))
proof["pins"].each{|p,h|raise unless Digest::SHA256.file("#{out}/#{p}").hexdigest==h}
sig=File.read(base)
params=[]
values=[]
proof["rows"].each do |row|
  name=row["name"]
  next unless %w[what order page].include?(name)
  next if name=="page" && !ENV["COLD_PAGE"]
  raise unless row["active"]
  type=row["type"]
  key=name[0].upcase
  bound="(#{type} | nil)"
  params<<"#{key} < #{bound} = #{bound}"
  values<<type
  line="def #{name}: () ?{ (?) -> untyped } -> "
  raise unless sig.include?(line+type)
  sig=sig.sub(line+type,line+key)
end
head="class ::Search[#{params.join(", ")}]"
head+="\n  def self.new: (untyped, untyped) ?{ (?) -> untyped } -> ::Search[#{values.join(", ")}]" unless ENV.fetch("HOLD","").split(",").include?("completed_new")
sig=sig.sub("class ::Search\n",head+"\n")
RBS::Parser.parse_signature(sig)
target="#{out}/sig/sigfactory/search.rbs"
File.write(target+".new",sig)
File.rename(target+".new",target)
puts head
