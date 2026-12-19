require "active_record"
require "sigfactory/reflect"
require "tmpdir"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:trays){}
Dir.mktmpdir do |root|
 path="#{root}/tray.rb"
 File.write(path,<<~SRC)
 class Tray < ActiveRecord::Base
   scope :empty_args, -> { where(*[]) }
   scope :empty_keys, -> { where(**{}) }
   scope :one, -> { where(id: 1) }
   scope :scalar, -> { 7 }
 end
 SRC
 load path
 names=%w[empty_args empty_keys one scalar]
 Sigfactory::Reflect::SCOPE_BODIES[Tray]=names.each_with_index.to_h{|n,i|[n,[path,i+2]]}
 missing,known=Sigfactory::Reflect.unshown_scopes(Tray,names,root,[root])
 p [missing.keys,known]
 raise unless Tray.empty_args.is_a?(ActiveRecord::QueryMethods::WhereChain) && Tray.empty_keys.is_a?(ActiveRecord::QueryMethods::WhereChain)
 raise unless known.include?("one") && missing.key?("scalar")
 raise unless known.include?("empty_args")==!ENV.key?("FIX") && known.include?("empty_keys")==!ENV.key?("FIX")
end
