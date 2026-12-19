require "active_support/core_ext/object/try"
require "json"
require "prism"
require_relative "inputs238"
sources=Inputs238.read(ARGV.fetch(0),"verify230").first
class Vote
  def self.find_by(**) = nil
  def self.where(**) = []
  def self.comment_vote_summaries(*) = {}
end
class Lookup261
  attr_accessor :result,:effect
  def preload(*) = self
  def find_by(**) = nil
  def find(*)
    effect.call
    result
  end
end
Story=Lookup261.new
Comment=Lookup261.new
class User261
  def is_admin? = true
  def id = 2
  def ids_replied_to(*) = []
end
class Host261
  attr_accessor :user
  def params = {id:[1]}
end
{"story"=>Story,"comment"=>Comment}.each do |key,lookup|
  file=key=="story" ? "app/controllers/concerns/story_finder.rb" : "app/controllers/comments_controller.rb"
  method="find_#{key}"
  node=Prism.parse(sources.fetch(file)).value.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==method}
  Host261.class_eval(node.slice,file,node.location.start_line)
  operations=key=="story" ? [:id,:current_vote=] : [:story_id,:id,:current_vote=,:vote_summary=,:current_reply=]
  host=Host261.new
  tested=0
  [nil,false,:replace,:preserve].each do |action|
    (0..operations.size).each do |n|
      operations.combination(n) do |enabled|
        host.user=User261.new
        lookup.effect=-> {host.user=(action==:replace ? User261.new : action) unless action==:preserve}
        result=lookup.result=[]
        enabled.each{|op|result.define_singleton_method(op){|*| 1}}
        missing=(operations-enabled).first if action
        begin
          actual=host.public_send(method)
          raise if missing || !actual.equal?(result)
        rescue NoMethodError=>e
          raise unless e.receiver.equal?(result) && e.name==missing
        end
        tested+=1
      end
    end
  end
  p [key,tested]
end
