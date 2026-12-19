require "active_record"
require "action_controller"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define { create_table(:notes) { |t| t.string :title } }
class Note < ActiveRecord::Base
  before_save { raise ActiveRecord::Rollback if title == "early" }
  before_commit { raise ActiveRecord::Rollback if title == "late" }
end
p ActiveRecord.version.to_s
[:symbol,:mixed,:permitted].each do |shape|
  %w[ok early late].each do |v|
    note = Note.create!(title:"old")
    arg = case shape
          when :symbol then {title:v}
          when :mixed then {title:"other","title"=>v}
          else ActionController::Parameters.new(title:v).permit(:title)
          end
    result = note.update!(arg)
    p [shape,v,result,note.reload.title]
    raise unless result == (v=="early" ? nil : true) && note.title == (v=="ok" ? v : "old")
  end
end
begin
  Note.new.update!(ActionController::Parameters.new(title:"unpermitted"))
  raise
rescue ActiveModel::ForbiddenAttributesError
end
# A joined transaction and a standalone call have different boundaries.
%w[ok early late].each do |v|
  note = Note.create!(title:"old")
  events = []
  outer = Note.transaction do
    value = note.update!(title:v)
    events << [:returned,value]
    :finished
  end
  p [:joined,v,events,outer,note.reload.title]
end
%w[early late].each do |v|
  a,b = 2.times.map { Note.create!(title:"old") }
  calls = []
  result = Note.transaction do
    copy = a
    calls << copy.update!(title:"changed")
    calls << b.update!(title:v)
    calls.last
  end
  p [:pair,v,calls,result,a.reload.title,b.reload.title]
  expected = v == "early" ? [[true,nil],nil,"changed","old"] : [[true,true],nil,"old","old"]
  raise unless [calls,result,a.title,b.title] == expected
end
