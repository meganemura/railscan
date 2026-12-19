require "active_record"
require "sigfactory/reflect"
require "tmpdir"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:bins){}
ActiveRecord::Base.connection.create_table(:parts){_1.integer :bin_id}
Dir.mktmpdir do |root|
 path="#{root}/bin.rb"
 File.write(path,<<~SRC)
 class Bin < ActiveRecord::Base
   default_scope { group(:id) }
   has_many :parts, -> { group(:id) }
 end
 class Part < ActiveRecord::Base
 end
 SRC
 load path
 Bin.create!
 Part.create!(bin_id:1)
 [Bin,Part].each do |klass|
   subjects=Sigfactory::Reflect.grouping(klass,[Bin,Part],root,Set.new).map{_1.fetch(:subject)}
   raise unless subjects==[klass==Bin ? "grouped relation" : "grouped proxy"]
   query=klass==Bin ? Bin.all : Bin.first.parts
   values=[query.count,query.size,query.minimum(:id),query.maximum(:id)]
   raise unless values.map(&:class)==[Hash,klass==Bin ? Hash : Integer,Hash,Hash]
   p [subjects,values]
 end
end
