require "active_record"
require "action_controller"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items){|t|t.string :name}
class Item < ActiveRecord::Base
  validates :name,presence:true
  def route(attributes,x,y,&effect)
    return :mismatch if x.nil? != y.nil?
    return :failure unless update(attributes)
    effect&.call(y)
    x ? [:forward,y] : :skip
  end
end
it=Item.create!(name:"a")
counts=Hash.new(0)
[nil,[],[1]].repeated_permutation(2) do |x,y|
  ["ok",""].each do |v|
    attrs=ActionController::Parameters.new(name:v).permit(:name)
    result=it.route(attrs,x,y)
    if result.is_a?(Array)
      raise unless Array===result.last && result.last.equal?(y)
      counts[:forward]+=1
    else
      counts[result]+=1
    end
  end
end
raise unless counts=={forward:4,skip:1,mismatch:8,failure:5}
attrs=ActionController::Parameters.new(name:"ok")
begin
  it.route(attrs,[],[])
  raise
rescue ActiveModel::ForbiddenAttributesError
end
bad=it.route(attrs.permit(:name),[],[]){|v|v << "wrong"}
raise unless bad.last==["wrong"]
p counts
