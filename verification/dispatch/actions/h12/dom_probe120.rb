require "nokogiri"
class ApplicationJob
  def self.queue_as(*) = nil
end
load "#{ARGV.fetch(0)}/app/jobs/send_webmention_job.rb"
job = SendWebmentionJob.new
raise unless job.endpoint_from_body("<html></html>").nil?
%w[webmention http://webmention.org/ http://webmention.org].each do |rel|
  raise unless job.endpoint_from_body(%Q{<link rel="#{rel}" href="local">}) == "local"
end
doc = Nokogiri::HTML('<a href="x"></a>')
nodes = doc.css("[href]")
raise if nodes.empty?
nodes.first.remove_attribute("href")
raise unless nodes.attribute("href").nil? && doc.css("[href]").empty?
raise unless job.endpoint_from_headers(nil).nil?
require "uri"
base = URI.parse("https://example.invalid/")
raise unless job.uri_to_absolute("https://example.invalid/a",base).is_a?(String)
raise unless job.uri_to_absolute("/a",base).is_a?(URI::Generic)
