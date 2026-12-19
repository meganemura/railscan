require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.execute("CREATE TABLE folders (id INTEGER PRIMARY KEY)")
ActiveRecord::Base.connection.execute("CREATE TABLE notes (id INTEGER PRIMARY KEY, folder_id INTEGER)")
class Folder < ActiveRecord::Base
  has_many :notes, inverse_of: :folder
end
class Note < ActiveRecord::Base
  belongs_to :folder
end
folder=Folder.create!
[1,2].each{|id|folder.notes.create!(id:id)}
[false,true].each do |loaded|
  notes=folder.reload.notes
  notes.load if loaded
  [nil,"1",["1"],["2","1"],["1","1"]].each do |input|
    begin
      rows=notes.find(Array(input))
    rescue ActiveRecord::RecordNotFound
      p [loaded,input,:missing]
      next
    end
    first,*rest=rows
    p [loaded,input,rows.class,first&.id,rest.map(&:id)]
    raise unless rows.is_a?(Array) && rows.all?(Note)
  end
  p [notes.where(id:1).class,Note.where(id:1).class]
end
require "action_controller"
params=ActionController::Parameters.new({})
first,*rest=folder.reload.notes.find(Array(params[:id]))
raise unless first.nil? && rest.empty?
begin
  first.move_to_position(nil.to_i,followed_by:rest)
  raise "expected missing receiver"
rescue NoMethodError => e
  raise unless e.receiver.nil? && e.name==:move_to_position
  p :empty_input_nil_receiver
end
