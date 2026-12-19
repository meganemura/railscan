# Only run in the disposable shop.
class AcceptingList < Array
  def update(*) = true
end
def paths(scope,id,admin)
  obj = scope.find_by(id:-1)
  obj ||= scope.find(id) if admin
  obj.id if admin && obj
  obj
end
def change(scope,id)
  obj = scope.find(id) if id
  obj ||= scope.new
  obj.update({})
  obj
end
Coupon.transaction do
  item = Coupon.create!(code:"IDS",percent:10)
  [[],[item.id]].each do |ids|
    raise unless paths(Coupon,ids,false).nil?
    [-> { paths(Coupon,ids,true) },-> { change(Coupon,ids) }].each do |f|
      begin
        f.call
        raise "array escaped"
      rescue NoMethodError => e
        raise unless Array === e.receiver && [:id,:update].include?(e.name)
      end
    end
  end
  raise unless paths(Coupon,item.id,true) == item && change(Coupon,item.id) == item
  fake = Object.new
  def fake.find(*) = AcceptingList.new
  raise unless Array === change(fake,[item.id])
  raise ActiveRecord::Rollback
end
puts "scalar, absent guard, empty and nonempty arrays, accepting override OK"
