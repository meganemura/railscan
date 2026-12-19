require "active_record"
require "prism"
class User
  def self.find_by(username:) = username=="found" ? new : nil
  def id = 42
end
class Probe
  include ActiveModel::Model
  attr_accessor :recipient_user_id, :url
end
class Example < Probe
  def set_domain_and_origin(*) = :sentinel
  attr_writer :normalized_url
end
module Utils
  URL_RE=/nevermatch/
  def self.normalize(v) = v
end
{"message"=>:recipient_username=,"story"=>:url=}.each do |model,name|
  node=Prism.parse_file("#{ARGV.fetch(0)}/app/models/#{model}.rb").value.breadth_first_search{|n|Prism::DefNode===n && n.name==name}
  Example.class_eval(node.slice)
end
x=Example.new
raise unless x.public_send(:recipient_username=,"found")=="found"
raise unless x.public_send(:recipient_username=,"missing").is_a?(ActiveModel::Error)
raise unless (x.recipient_username="missing")=="missing"
raise unless x.public_send(:url=," ").nil? && x.public_send(:url=,"abc")==:sentinel
raise unless (x.url="abc")=="abc"
