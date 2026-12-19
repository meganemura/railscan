require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:examples) { _1.integer :group_id }
class Example < ActiveRecord::Base; end
class Wrapper
  delegate :length,:size,:any?,:empty?,to: :@items
  def initialize(items)
    @items=items
  end
end
2.times { Example.create!(group_id:1) }
group=Example.group(:group_id)
w=Wrapper.new(group)
raise unless w.size=={1=>2} && !group.loaded?
raise unless w.any? && !w.empty?
raise unless w.length==1 && group.loaded? && w.size==1
raise unless Wrapper.new([1]).any? { break "escape" }=="escape"
puts "unloaded grouped size Hash, loaded size Integer, block break String"
