require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:probe_rows) { |t| t.integer :n }
class ProbeRow < ActiveRecord::Base
  def run(mode)
    before=self
    transaction do
      raise "changed self" unless equal?(before)
      case mode
      when :normal then 7
      when :rollback then raise ActiveRecord::Rollback
      when :error then raise ArgumentError
      when :early then return :left
      when :nested then transaction { raise ActiveRecord::Rollback }
      end
    end
  end
end
row=ProbeRow.new
result=%i[normal rollback early nested error].map do |mode|
  row.run(mode)
rescue ArgumentError
  :exception
end
raise unless result==[7,nil,:left,nil,:exception]
p ActiveRecord.version.to_s,result
