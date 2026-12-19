require "digest"
require "active_support"
require "active_support/core_ext/object/try"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/filters"
require "nokogiri"
src=File.read("#{ARGV.fetch(0)}/app/models/story.rb")
raise unless Digest::SHA256.hexdigest(src)=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
class Html226
  def initialize(html)
    @fetched_response=Struct.new(:body).new(html)
    @fetched_attributes={url:"original",title:""}
  end
  def valid_canonical_uri?(url) = url=="accepted"
end
Html226.class_eval(src.lines[1181..1243].join+src.lines[1311..1314].join)
cases={
  ""=>["","original"],
  "<title>  Hello  world </title>"=>["Hello world","original"],
  '<meta property="og:title"><title>fallback</title>'=>["fallback","original"],
  '<meta name="title" content="first"><title>fallback</title>'=>["first","original"],
  '<title>猫 – Site</title><meta property="og:site_name" content="Site">'=>["猫","original"],
  '<link rel="canonical" href="accepted">'=>["","accepted"],
  '<link rel="canonical" href="ignored">'=>["","original"]
}
cases.each do |html,expected|
  result=Html226.new(html).fetched_attributes_html
  raise result.inspect unless result.values_at(:title,:url)==expected
end
raise unless "x"[0,-1].nil?
raise unless Object.new.try(:text).nil?
puts "7 HTML continuations OK"
