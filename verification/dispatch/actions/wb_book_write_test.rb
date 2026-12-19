require "active_record"
require "action_controller"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:documents){|t|t.string :title}
class Document < ActiveRecord::Base
end
d=Document.create!
def input(value)
  ActionController::Parameters.new(doc:value).require(:doc).permit(:title)
end
raise unless d.update!(input({title:"first"})) && d.reload.title=="first"
raise unless d.update!(input({title:["ignored"]})) && d.reload.title=="first"
begin
  d.update!(ActionController::Parameters.new(title:"other"))
  raise
rescue ActiveModel::ForbiddenAttributesError
end
begin
  input(nil)
  raise
rescue ActionController::ParameterMissing
end
begin
  input("scalar")
  raise
rescue NoMethodError => e
  raise unless e.name==:permit
end
puts "normal, filtered, unpermitted, missing, scalar ok"
