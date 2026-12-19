require "digest"
src=File.read("#{ARGV.fetch(0)}/app/models/topic.rb")
raise unless Digest::SHA256.hexdigest(src)=="2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79"
class Destination220
  def new_record? = false
end
Destination220.class_eval(src.lines[182..191].join)
class Item220
  attr_accessor :topic,:topic_change_action,:fail
  def save!
    raise "invalid" if fail
    true
  end
end
dest=Destination220.new
item=Item220.new
first=Object.new
item.topic=first
raise unless dest.take(item,"moving").equal?(first) && item.topic.equal?(dest) && item.topic_change_action.nil?
item.topic=nil
raise unless dest.take(item,"missing").nil?
item.fail=true
begin
  dest.take(item,"failure")
  raise "unexpected normal"
rescue RuntimeError=>e
  raise unless e.message=="invalid" && item.topic_change_action.nil?
end
puts "original identity / intervening nil / abnormal cleanup OK"
