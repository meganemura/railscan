require "json"
require "openssl"
require "active_model"
require "active_support/core_ext/object/blank"
require_relative "inputs238"
src=Inputs238.read(ARGV.first,"verify230").first.fetch("app/models/mastodon_app.rb")
class Sponge
  OTHER_PEOPLES_PROBLEMS=[IOError]
  Result=Struct.new(:body)
  def fetch(*)
    body=Thread.current[:stub].shift
    raise body if Exception===body
    Result.new(body) unless body.nil?
  end
end
class App242
  include ActiveModel::Model
  attr_accessor :name,:client_id,:client_secret,:redirect_uri
end
App242.class_eval(src.lines[58..104].join,"app/models/mastodon_app.rb",59)
a=App242.new(name:"example")
def request(app,*bodies)
  Thread.current[:stub]=bodies
  app.token_and_user_from_code("dummy")
end
first='{"access_token": [1]}'
raise unless request(a,nil).nil? && request(a,first,nil).nil?
raise unless request(a,'{}')==[nil,nil]
raise unless request(a,first,'{"username":{"x":1}}')==[[1],{"x"=>1}]
raise unless request(a,'"access_token"','"username"')==["access_token","username"]
["{",IOError.new,OpenSSL::SSL::SSLError.new].each{|bad|raise unless ActiveModel::Error===request(a,bad)}
begin
  request(a,"[]")
  raise "unexpected return"
rescue TypeError
end
puts "nil x2, empty pair, nested pair, string slice pair, rescue x3, exceptional array"
