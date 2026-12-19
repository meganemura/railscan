require "json"
Coupon.transaction do
  row = Coupon.create!(code:"BOUNDARY",percent:10)
  missing = Coupon.maximum(:id)+1
  [row.id,missing].each do |id|
    absent = id == missing
    item = Coupon.find_or_initialize_by(id:id)
    raise unless item.new_record? == absent
    raise unless Coupon.where(id:id).first.nil? == absent
    raise unless Coupon.preload(:orders).find_by(id:id).nil? == absent
    begin
      Coupon.find_by!(id:id)
      raise if absent
    rescue ActiveRecord::RecordNotFound
      raise unless absent
    end
  end
  raise unless Coupon.first(1).is_a?(Array)
  raise ActiveRecord::Rollback
end
puts "hit/miss and count control ok"
