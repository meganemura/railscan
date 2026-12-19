require "json"
require "prism"
require_relative "inputs238"
sources=Inputs238.read(ARGV.fetch(0),"verify230").first
path="app/models/mod_note.rb"
tree=Prism.parse(sources.fetch(path)).value
class InactiveUser
  def self.inactive_user = Object.new
end
class Time
  def self.current = now
end
class Routes
  def self.comment_target_url(*) = "/c"
  def self.user_url(*) = "/u"
end
host=Class.new
Object.const_set(:ModNote,host)
%i[create_without_dupe! record_reparent! tattle_on_max_depth_limit].each do |method|
  d=tree.breadth_first_search{|n|Prism::DefNode===n && n.name==method}
  host.class_eval(d.slice,path,d.location.start_line)
end
class ModNote
  def self.create!(*) = new
  attr_accessor :moderator,:note
end
User=Struct.new(:username,:invited_by_user,:mod_notes)
Parent=Struct.new(:short_id,:user)
author=User.new("a",nil,[])
parent=Parent.new("id",author)
def missing(name)
  yield
  raise "unexpected normal result"
rescue NoMethodError=>e
  raise unless e.receiver.nil? && e.name==name
end
missing(:username){ModNote.record_reparent!(author,author,"reason")}
missing(:mod_notes){ModNote.tattle_on_max_depth_limit(nil,parent)}
missing(:username){ModNote.tattle_on_max_depth_limit(author,Parent.new(nil,nil))}
raise unless ModNote.tattle_on_max_depth_limit(author,parent).is_a?(ModNote)
latest=ModNote.new
latest.note="same"
author.mod_notes<<latest
raise unless ModNote.create_without_dupe!(user:author,moderator:nil,note:"same").equal?(latest)
foreign=Struct.new(:moderator,:note).new(nil,"same")
author.mod_notes<<foreign
raise unless ModNote.create_without_dupe!(user:author,moderator:nil,note:"same").equal?(foreign)
puts "nil inviter, nil parent owner, nil comment owner, creation, duplicate identity, foreign association checked"
