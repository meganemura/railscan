# A bounded replay of one registered callback and its successor, without Rails boot.
require "prism"
require "digest"
source=File.read(ARGV.fetch(0))
raise unless Digest::SHA256.hexdigest(source)=="6e34f4756e157635f85e2dde00533e8bd6306f125bf825d3719dc0afc251f374"
body=Prism.parse(source).value.statements.body.first.body.body
class Probe
  attr_accessor :mail
  class Query
    def self.where(**) = []
  end
  User=Comment=Story=Query
  def params = self
  def dig(*) = nil
  def mod_mail_params = {}
  def render(*) = nil
  def redirect_to(*) = nil
  def initialize(value)
    @mod_mail=value
  end
end
body.grep(Prism::DefNode).select{|m|%i[update parse_references_and_recipients].include?(m.name)}.each do |m|
  Probe.class_eval(m.slice)
end
class RecordProbe
  attr_accessor :recipients,:comment_references,:story_references,:updated
  def update(*)
    @updated=true
    false
  end
end
def replay(value,skip:false,replace:false)
  controller=Probe.new(value)
  controller.parse_references_and_recipients unless skip
  controller.instance_variable_set(:@mod_mail,nil) if replace
  controller.update
  value.updated
rescue NoMethodError=>e
  raise unless e.receiver.nil?
  e.name
end
paths=[replay(nil),replay(RecordProbe.new),replay(nil,skip:true),replay(RecordProbe.new,replace:true)]
raise unless paths==[:recipients=,true,:update,:update]
p paths
