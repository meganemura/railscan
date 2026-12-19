class SiblingController < ActionController::Base
  def index
    Coupon.new
  end

  def related
    index
  end
end
