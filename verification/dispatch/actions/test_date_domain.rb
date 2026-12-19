require "active_support/all"
require "digest"
file=ARGV.fetch(0)
raise unless Digest::SHA256.file(file).hexdigest=="fa2bbafc07877c5472aa731bdd88347c8ee3252712f516476b8bfd87618cf8e9"
load file
def member?(x)
  case x
  when Array then x.all?{|v|member?(v)}
  when Hash then x.all?{|k,v| String===k && member?(v)}
  when Integer,Float,String,true,false,nil,Date,Time,ActiveSupport::TimeWithZone then true
  else false
  end
end
Time.zone="UTC"
[true,false].each do |mode|
  ActiveSupport.parse_json_times=mode
  doc=ActiveSupport::JSON.decode('[{"d":"2025-01-02","t":"2025-01-02T03:04:05Z"}]')
  d,t=doc.first.values
  raise unless d.class==(mode ? Date : String)
  raise unless t.class==(mode ? ActiveSupport::TimeWithZone : String)
  [doc,doc.first,d,t].each{|x|raise unless member?(x) && member?(Array(x)) && String===x.to_s}
  p [mode,d.class,t.class,Array(t).size]
end
