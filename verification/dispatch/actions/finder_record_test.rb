require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items) { |t| t.string :code }
class Item < ActiveRecord::Base
  attr_accessor :score
end
class Reader
  def initialize
    @user=Object.new
    def @user.allowed? = true
  end

  def read(id,change:false)
    item=Item.find_by(code:"unknown")
    item ||= Item.find(id) if @user&.allowed?
    @user=nil if change
    if @user && item
      item.score=1
    end
    item
  end
end
id=Item.create!(code:"A").id
raise unless Reader.new.read(id).score==1
[[id],[]].each do |ids|
  begin
    Reader.new.read(ids)
    raise "expected writer failure"
  rescue NoMethodError => ex
    raise unless ex.name==:score= && Array===ex.receiver
  end
  raise unless Reader.new.read(ids,change:true).is_a?(Array)
end
puts "scalar, singleton and empty arrays, changed receiver checked"
