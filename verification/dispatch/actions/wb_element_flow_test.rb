require "uri"
def facts(a)
  [!a.empty? && String===a.first, a.all?(String)]
end
a=["one","two"]
other=a
raise unless facts(a)==[true,true]
other[1]=1
raise unless facts(a)==[true,false]
other[0]=nil
raise unless facts(a)==[false,false]
other.clear
raise unless facts(a)==[false,true]
other << "item"
seen=[]
a.each do |value|
  seen << value
  other << 3 if seen.one?
end
raise unless seen==["item",3]
[1,nil].each do |v|
  begin
    URI.parse(v)
    raise "unexpected normal exit"
  rescue URI::InvalidURIError
  end
end
base,full,held,*variants=ARGV
read=->(dir){File.readlines(dir+"/oauth/client.rbs")}
raise unless read[base]==read[held]
raise unless [full,*variants].map { read[_1].join.scan(/(?:request_value (?:redirect_uri|presented)|document_value redirect_uri|::String registered,)/).size }==[4,3,2,2,3]
