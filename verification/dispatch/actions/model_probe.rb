class ExampleController
  def build
    return redirect_to("/") if denied
    Coupon.new
  end
  def index
    return redirect_to("/") if denied
    Coupon.where(id: 1)
  end
  def empty
    Coupon.where
  end
  def forward
    index
  end
  def twice
    forward
  end
  def make
    build
  end
  def other
    Order.where(id: 1)
  end
end
