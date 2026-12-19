require "uri"
def project(value)
  parsed=URI.parse(value)
  %w[http https].include?(parsed.scheme) ? parsed.host : value
end
wrapper=Class.new { def to_str = "local" }.new
raise unless project(wrapper).equal?(wrapper)
raise unless project("https:abc").nil? && project("https://example.org")=="example.org"
[nil,1,1.0,true,false,[],{}].each do |v|
  begin
    project(v)
    raise "unexpected normal return"
  rescue URI::InvalidURIError
  end
end
base,full,held,*partial=ARGV
read=->(dir){File.readlines(dir+"/oauth/client.rbs")}
raise unless read[base]==read[held]
raise unless [full,*partial].map { (read[_1]-read[base]).size }==[3,1,2,2]
