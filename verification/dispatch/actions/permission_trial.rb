P = ActionController::Parameters
raise if P.permit_all_parameters
Coupon.transaction do
  source = P.new(item:{code:"X",percent:17,ignored:true})
  raw = source.require(:item)
  raise if raw.permitted?
  variants = [raw.permit(:code,:percent),source.expect(item:[:code,:percent]),raw.permit(:code).merge(percent:17)]
  variants.each do |attributes|
    raise unless attributes.permitted? == true && !attributes.key?(:ignored)
    coupon = Coupon.new(attributes)
    raise unless coupon.percent == 17 && coupon.code == "X"
    coupon.assign_attributes(attributes)
    raise unless coupon.update(attributes)
  end
  [:new,:create,:create!,:assign_attributes,:update].each do |name|
    begin
      receiver = [:new,:create,:create!].include?(name) ? Coupon : Coupon.new
      receiver.public_send(name,raw)
      raise "raw accepted"
    rescue ActiveModel::ForbiddenAttributesError,ActionController::UnfilteredParameters => error
      p [name,error.class]
    end
  end
  # Permission alone is not a key-set proof.
  begin
    Coupon.new(raw.permit(:ignored))
    raise "unexpected key accepted"
  rescue ActiveModel::UnknownAttributeError
  end
  raise ActiveRecord::Rollback
end
puts "3 allowed, 5 forbidden, 1 unknown attribute"
