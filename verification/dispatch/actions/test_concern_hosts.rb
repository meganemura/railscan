require "active_support"
require "active_support/concern"

module FixtureConcern
  extend ActiveSupport::Concern
  class_methods do
    def origin
      [self, label]
    end
    private
    def label
      :shared
    end
  end
end
first=Class.new { include FixtureConcern }
second=Class.new { include FixtureConcern }
child=Class.new(first)
owner=FixtureConcern::ClassMethods
raise unless [first,second,child].all? { |c| c.method(:origin).owner==owner && c.origin==[c,:shared] }
raise if child.respond_to?(:label)
child.define_singleton_method(:label) { :local }
raise unless child.method(:origin).owner==owner && child.origin==[child,:local]
raise unless first.origin==[first,:shared]
front=Module.new do
  def origin
    [:wrapper,super]
  end
end
first.singleton_class.prepend(front)
raise unless child.method(:origin).owner==front && child.origin==[:wrapper,[child,:local]]
raise unless second.method(:origin).owner==owner && second.origin==[second,:shared]
puts "shared owner, private self dispatch, inherited prepend and independent host OK"
