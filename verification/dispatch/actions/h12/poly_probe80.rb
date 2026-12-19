class ApplicationRecord
  class << self
    def belongs_to(*) = nil
    def validates(*) = nil
    def scope(*) = nil
    def before_validation(*) = nil
  end
  attr_accessor :notifiable
end
module Token; end
class Message; end
class ModMailMessage; end
class Comment
  def comment = "x"
end
module Markdowner
  USERNAME_MENTION = /@/
end
load "#{ARGV.fetch(0)}/app/models/notification.rb"
n = Notification.new
raise unless n.should_display?.nil?
n.notifiable = Message.new
raise unless n.should_display? == true
begin
  n.should_display_comment?
  raise
rescue NoMethodError => e
  raise unless e.name == :comment
end
n.notifiable = Comment.new
def n.user_wants_notification?
  super.tap { self.notifiable = Message.new }
end
begin
  n.should_display?
  raise
rescue NoMethodError => e
  raise unless e.name == :story && e.receiver.is_a?(Message)
end
