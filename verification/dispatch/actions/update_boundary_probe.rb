require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:entries){|t|t.string :label}
class Entry < ActiveRecord::Base
  attr_accessor :mode
  before_update do
    raise ActiveRecord::Rollback if mode==:before
    throw :abort if mode==:abort
  end
  after_update {raise ActiveRecord::Rollback if mode==:after}
  after_update_commit {raise ActiveRecord::Rollback if mode==:commit}
end
p ActiveRecord.version.to_s
%i[ok before after commit abort].product([false,true]).each do |mode,outer|
  row=Entry.create!(label:"old")
  row.mode=mode
  result=:no_return
  call=-> {result=row.update!(label:"new")}
  begin
    outer ? Entry.transaction{call.call} : call.call
  rescue ActiveRecord::RecordNotSaved=>e
    result=e.class.name
  end
  expected={ok:true,before:nil,after:nil,commit:true,abort:"ActiveRecord::RecordNotSaved"}
  saved=[:ok,:commit].include?(mode) || (mode==:after && outer)
  raise unless result==expected.fetch(mode) && Entry.find(row.id).label==(saved ? "new" : "old")
  p [mode,outer,result,Entry.find(row.id).label]
end
