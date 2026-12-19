require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:notes){|t|t.string :title,null:false}
class Note < ActiveRecord::Base
  validates :title,presence:true
  after_update { raise ActiveRecord::Rollback if title=="rollback" }
  def change(value)
    transaction { update!(title:value) }
  end
end
class OtherNote < Note
  def update!(_attrs) = false
end
[false,true].each do |outer|
  ["after","rollback",nil].each do |value|
    n=Note.create!(title:"before")
    result=begin
      outer ? Note.transaction{n.change(value)} : n.change(value)
    rescue ActiveRecord::RecordInvalid
      :invalid
    end
    raise unless result=={"after"=>true,"rollback"=>nil,nil=>:invalid}.fetch(value)
    raise unless value || (n.title.nil? && n.reload.title=="before")
  end
end
raise unless OtherNote.new.change("after")==false
puts "6 transaction cases and override ok"
