require "active_record"
require "active_job"
ActiveJob::Base.logger=nil
class ExampleJob < ActiveJob::Base
  self.queue_adapter=:test
  before_enqueue { throw :abort if arguments.first==:stop }
  def perform(*) = 42
end
raise unless ExampleJob.perform_later.is_a?(ExampleJob)
raise unless ExampleJob.perform_later(:stop)==false
raise unless ExampleJob.perform_now==42
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:clients)
db.create_table(:tokens) { |t| t.integer :client_id; t.integer :user_id }
class Client < ActiveRecord::Base; end
class Token < ActiveRecord::Base; end
id=Client.create!.id
[nil,id,id].each { |k| Token.create!(client_id:k,user_id:1) }
raise unless Token.group(:client_id).distinct.count(:user_id)=={nil=>1,id=>1}
rows=Token.where(client_id:Client.select(:id))
raise unless rows.group(:client_id).distinct.count(:user_id)=={id=>1}
raise unless rows.group(:user_id).group(:client_id).count.keys==[[1,id]]
p [ActiveRecord.version.to_s,ActiveJob.version.to_s]
