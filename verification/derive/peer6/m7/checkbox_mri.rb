require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define do
  create_table(:volumes){|t|t.boolean :visible}
end
class Volume < ActiveRecord::Base
end
v=Volume.new
["0","1","0",""].zip([false,true,false,nil]).each do |raw,expected|
  returned=v.public_send(:visible=,raw)
  raise unless returned.equal?(raw) && v.visible==expected
end
require "action_controller"
request=ActionController::Parameters.new(book:{title:"Example",everyone_access:"1"},remove_cover:"true")
params=request.fetch(:book,{}).permit(:title,:everyone_access,:remove_cover)
raise unless params.permitted? && !params.key?(:remove_cover)
nested=ActionController::Parameters.new(book:{remove_cover:"true"})
raise unless nested.fetch(:book,{}).permit(:remove_cover).key?(:remove_cover)
bad=ActionController::Parameters.new(user:{name:42}).require(:user).permit(:name)
raise unless bad[:name]==42
merged=params.merge(role: :administrator)
raise unless merged.permitted? && merged[:role]==:administrator
puts "AR #{ActiveRecord.version}, ActionPack #{ActionPack.version}: checkbox and parameter controls"
