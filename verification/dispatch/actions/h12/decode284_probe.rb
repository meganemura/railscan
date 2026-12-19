require "json"
require "prism"
require "cgi"
require "active_support/core_ext/object/blank"
require_relative "inputs238"
root=ARGV.fetch(0)
proof=JSON.parse(File.read("#{root}/decode283-proof.json"))
sources=Inputs238.read(root,"verify230").first
file="tmp/ix136/extras/html_encoder.rb"
raise unless Digest::SHA256.file(file).hexdigest==proof["extras_sha"]
module HtmlEncoder;end
def extract284(source,name)
  Prism.parse(source).value.breadth_first_search{|n|Prism::DefNode===n && n.name==name}.slice
end
HtmlEncoder.singleton_class.class_eval(extract284(File.read(file),:decode))
host=Struct.new(:description,:markeddown_description,:story_text)
host.class_eval(extract284(sources.fetch("app/models/story.rb"),:description_or_story_text))
item=host.new("yes","<b>hello &amp; bye</b>",nil)
raise unless item.description_or_story_text=="hello & bye"
raise unless item.description_or_story_text(7)=="hello"
empty=host.new(nil,nil,nil)
raise unless empty.description_or_story_text==""
text=Struct.new(:body).new("abc")
raise unless host.new(nil,nil,text).description_or_story_text=="abc"
begin
  host.new("yes",nil,nil).description_or_story_text
  raise "nil was not guarded"
rescue NoMethodError=>e
  raise unless e.name==:gsub
end
# Simulate a decoder raising inside the rescue range without changing CGI globally.
decoder=Module.new
decoder.define_singleton_method(:unescape_html){|s|raise Encoding::CompatibilityError}
HtmlEncoder.singleton_class.const_set(:CGI,decoder)
raise unless item.description_or_story_text=="hello &amp; bye"
raise unless HtmlEncoder.decode(42)==42
bad=Object.new
def bad.to_s = 42
raise unless host.new(nil,nil,Struct.new(:body).new(bad)).description_or_story_text==42
puts "decode, truncate, nil, body, exception, rescue, non-string, custom conversion checked"
