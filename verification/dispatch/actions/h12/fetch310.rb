require "net/http"
require "timeout"
require "json"
require "prism"
require_relative "inputs238"
src=Inputs238.read(ARGV.fetch(0),"verify230").first
raw=File.read("tmp/ix136/extras/sponge.rb")
raise unless Digest::SHA256.hexdigest(raw)=="54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2"
class TooManyRedirects < StandardError; end
class MaxBodyBytesReached < StandardError; end
class Offline310
  OTHER_PEOPLES_PROBLEMS=[TooManyRedirects]
  def initialize(*responses) = @responses=responses
  def timeout = 2
  def max_body_bytes = 16
  def dputs(*) = nil
  def request(_)
    r=@responses.shift or raise "unexpected request"
    raise r if Exception===r
    yield r
    r
  end
end
# Only execute the request loop and response tail. No DNS, socket or actual job writes.
Offline310.class_eval(raw.lines[142,2].join+<<~STUB+raw.lines[238..311].join)
  host=self
  path="/"
  send_headers={}
  uri=URI.parse(url)
STUB
def response310(klass,*parts)
  r=klass.new("1.1","200","test")
  r.define_singleton_method(:read_body){|&b|parts.each(&b)}
  r.define_singleton_method(:body){@body}
  r
end
url="https://example.invalid/"
ok=->(*parts){response310(Net::HTTPOK,*parts)}
redirect=response310(Net::HTTPFound)
redirect["Location"]="/next"
raise unless Offline310.new(redirect,ok.call("a","b")).fetch(url).body=="ab"
raise unless Offline310.new(response310(Net::HTTPNotFound)).fetch(url).nil?
raise unless Offline310.new(Timeout::Error.new).fetch(url).nil?
raise unless Offline310.new(ok.call("x"*17)).fetch(url).nil?
raise unless Offline310.new(*Array.new(10,redirect)).try_fetch(url).nil?
raise unless Offline310.new(ok.call).fetch(url).body==""
job=Class.new
tree=Prism.parse(src.fetch("app/jobs/fetch_iana_tlds_job.rb")).value
job.class_eval(tree.breadth_first_search{|n|Prism::DefNode===n && n.name==:decode_response}.slice)
raise unless job.new.decode_response(Offline310.new(ok.call("#test COM ORG")).fetch(url))=="com org"
unstable=ok.call
values=["x",nil]
unstable.define_singleton_method(:body){values.shift}
raise if unstable.body.nil?
begin
  job.new.decode_response(unstable)
  raise "guard did not guarantee stability"
rescue NoMethodError=>e
  raise unless e.name==:split
end
puts "offline response controls passed"
