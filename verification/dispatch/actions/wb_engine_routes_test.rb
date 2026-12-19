require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
data=JSON.parse(File.read(out+".json"))
raise unless data["applied"].size==8
routes="railtie_routes_url_helpers"
{"missing"=>[routes,"railtie_helpers_paths"],"reload"=>["table_name_prefix"],
 "lazy"=>[routes],"html"=>%w[html_document_class html_document_fragment_class]}.each do |dep,lost|
  check=JSON.parse(File.read(out+"-"+dep+".json"))
  raise unless check["applied"]==data["applied"]-lost
  src=File.read(out+"-"+dep+"/action_text.rbs")
  data["rules"].each do |name,(type,_)|
    expected=lost.include?(name) ? "untyped" : type
    raise unless src.lines.find{|s|s.include?("def self.#{name}:")}.end_with?("} -> "+expected+"\n")
  end
end
# Existing methods prevent installation.
host=Module.new
def host.railtie_namespace = 0
host.define_singleton_method(:railtie_namespace){Class.new} unless host.respond_to?(:railtie_namespace)
raise unless host.railtie_namespace==0
