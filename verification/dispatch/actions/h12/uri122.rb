load File.join(__dir__,"dom119.rb")
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
path = "#{root}/sig/sigfactory/send_webmention_job.rbs"
text = File.read(path)
rules = {
 "uri_to_absolute"=>["::String uri, ::URI::Generic req_uri","(::String | ::URI::Generic)",%w[closed_helpers string_header ordinary_attribute standard_css standard_uri]],
 "send_webmention"=>["::String source, ::String target, (::String | ::URI::Generic) endpoint",nil,%w[closed_helpers standard_uri ordinary_attribute string_header standard_css route_string stable_url]]
}
rules.each do |name,(args,type,deps)|
  next if held.intersect?(deps)
  text.sub!(/^  def #{name}: .*$/) do |line|
    line.sub!(/: \([^)]*\)/,": (#{args})") or raise
    line.sub!(/ -> untyped$/, " -> #{type}") if type
    line
  end or raise
end
File.write(path,text)
File.write("#{root}/uri122-proof.json",JSON.pretty_generate({held:,rules:,parent:"dom119-proof.json"}))
