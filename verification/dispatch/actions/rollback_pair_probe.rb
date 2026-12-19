require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:pair_rows)
class PairRow < ActiveRecord::Base
  attr_accessor :mode
  before_create do
    raise ActiveRecord::Rollback if mode==:callback
    throw :abort if mode==:abort
  end
end
outcomes=%i[ok ordinary outer callback abort].map do |mode|
  pair=PairRow.transaction do
    raise ArgumentError if mode==:ordinary
    raise ActiveRecord::Rollback if mode==:outer
    row=PairRow.create!(mode:mode)
    [row,row]
  end
  a,b=pair
  [mode,a&.persisted?,b&.persisted?]
rescue ArgumentError,ActiveRecord::RecordNotSaved=>e
  [mode,e.class]
end
p outcomes
raise unless outcomes[0..2]==[[:ok,true,true],[:ordinary,ArgumentError],[:outer,nil,nil]]
