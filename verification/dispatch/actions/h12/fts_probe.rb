require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:items){|t|t.string :label;t.string :note;t.integer :counter}
EVENTS=[]
module Indexing
  def self.[](*cols)
    Module.new do
      extend ActiveSupport::Concern
      included do
        after_create do |record|
          EVENTS<<[:create,record.class.name,cols.map{|key|record.public_send(key)}]
        end
        after_update do |record|
          if cols.map{|key|record.saved_change_to_attribute(key)}.any?
            EVENTS<<[:update,record.class.name,cols.map{|key|record.public_send(key)}]
          end
        end
      end
    end
  end
end
class Item < ActiveRecord::Base
  include Indexing[:label,:note]
end
class Variant < Item
  def label = 7
end
item=Item.create!(label:"a")
item.update!(counter:1)
raise unless EVENTS.size==1
item.update!(note:"b")
Variant.create!(label:"c")
raise unless EVENTS==[[:create,"Item",["a",nil]],[:update,"Item",["a","b"]],[:create,"Variant",[7,nil]]]
p EVENTS
