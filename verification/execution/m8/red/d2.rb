require "active_record"
require "sigfactory/contracts"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:records){}
class Record < ActiveRecord::Base; end
members=Sigfactory::Contracts.read(File.read("main/lib/sigfactory/contracts.json")).select { _1.name.include?("record_presence:") }.flat_map(&:typed)
raise unless members.size==2
[Record.new,Record.create!,Record.create!.destroy!].each do |x|
 members.each do |m|
  raise unless x.method(m.name).owner==ActiveRecord::Core && m.type=="() -> #{x.public_send(m.name)}"
 end
end
puts "D2 6/6"
