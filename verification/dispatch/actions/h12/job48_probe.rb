require "active_record"
require "digest"
file = "#{ARGV.fetch(0)}/app/models/mod_notification.rb"
raise unless Digest::SHA256.file(file).hexdigest == "bc3ebfa132c71a0d6295fcb1dfd43ca2ea978193c2cf53414bf39ead7870e53f"
class User
  def self.active = self
  def self.moderators = [1,2]
end
class ModNotification
  def self.find_or_create_by!(user:, **)
    raise ActiveRecord::RecordNotUnique if user == 2
    new
  end
end
ModNotification.class_eval(File.readlines(file)[35...-1].join, file, 36)
foreign = Data.define(:flags)
raise unless ModNotification.notice_comment(foreign.new(0)).nil?
rows = ModNotification.notice_comment(foreign.new(2))
raise unless rows.one? && rows.first.is_a?(ModNotification)
def ModNotification.find_or_create_by!(**) = :other
raise unless ModNotification.notice_comment(foreign.new(2)) == [:other,:other]
