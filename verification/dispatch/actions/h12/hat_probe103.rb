require "active_record"
require "action_controller"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items) { |t| t.string :hat }
class Item < ActiveRecord::Base
  before_save { raise ActiveRecord::Rollback if hat == "rollback" }
end
x = Item.create!
p = ActionController::Parameters.new(item: {hat: "item", reason: "r"}).require(:item)
begin
  x.update!(p)
  raise
rescue ActiveModel::ForbiddenAttributesError
end
attrs = p.permit(:hat,:reason).except(:reason)
raise unless attrs.permitted? && x.update!(attrs) == true
raise unless x.update!(attrs.merge(hat:"rollback")).nil?
raise unless x.destroy!.equal?(x)
