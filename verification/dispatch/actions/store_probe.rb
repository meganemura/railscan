require "active_record"
require "activerecord-typedstore"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:probe_rows) { |t| t.text :settings }
class ProbeRow < ActiveRecord::Base
  typed_store :settings do |s|
    s.boolean :enabled, default: false
  end
end
p [ActiveRecord.version.to_s,ProbeRow.method_defined?(:enabled?)]
[false,true,nil].each do |value|
  row=ProbeRow.new(enabled:value)
  p [value,row.enabled,row.enabled?,row.method(:enabled?).owner]
  raise unless [false,true].include?(row.enabled?)
end
