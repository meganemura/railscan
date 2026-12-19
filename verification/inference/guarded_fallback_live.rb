# frozen_string_literal: true
require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items) { |t| t.string :code }
class Item < ActiveRecord::Base
  attr_accessor :rank
end
class Viewer
  def admin? = true
end
class Lookup
  def initialize(actor,ids,clear:false)
    @actor,@ids,@clear = actor,ids,clear
  end
  def ids
    @actor = nil if @clear
    @ids
  end
  def fetch(code = "b")
    item = Item.find_by(code: code)
    item ||= Item.find(ids) if @actor&.admin?
    if @actor && item
      item.rank = 1
    end
    item
  end
end
id = Item.create!(code:"a").id
actor = Viewer.new
raise unless Lookup.new(actor,[id]).fetch("a").rank == 1
raise unless Lookup.new(nil,[id]).fetch("b").nil?
raise unless Lookup.new(actor,id).fetch("b").rank == 1
[[],[id]].each do |ids|
  begin
    Lookup.new(actor,ids).fetch("b")
    raise "array escaped"
  rescue NoMethodError => e
    raise unless e.name == :rank= && Array === e.receiver
  end
  raise unless Lookup.new(actor,ids,clear:true).fetch("b").map(&:id) == ids
end
puts "3 ordinary exits, 2 exceptional array paths, 2 array exits after invalidation"
