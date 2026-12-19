class DispatchProbeController < ActionController::Base
  before_action :halt, only: :halted
  after_action :record, only: %i[all empty halted failed]
  attr_reader :result
  def all
    @rows = Coupon.where(code: "AFTER")
    head :ok
  end
  def empty
    @rows = Coupon.none
    head :ok
  end
  def halted
    raise "halt ignored"
  end
  def failed
    @rows = Coupon.all
    raise ArgumentError, "failed"
  end
  private
  def halt
    head :forbidden
  end
  def record
    @result = @rows.where(code: "AFTER").touch_all(:read_at)
  end
end

Coupon.transaction do
  Coupon.connection.add_column(:coupons, :read_at, :datetime)
  Coupon.reset_column_information
  Coupon.create!(code: "AFTER", percent: 10)
  {all: 1, empty: 0, halted: nil, failed: nil}.each do |action, expected|
    controller = DispatchProbeController.new
    begin
      controller.dispatch(action.to_s, ActionDispatch::Request.new(Rack::MockRequest.env_for("/")), ActionDispatch::Response.new)
      raise if action == :failed
    rescue ArgumentError => e
      raise unless e.message == "failed" && action == :failed
    end
    p [action,controller.result]
    raise unless controller.result == expected
  end
  r = Customer.new.orders.merge(Order.none).order(:id).preload(:customer)
  p [r.class.name, r.is_a?(ActiveRecord::Relation), r.is_a?(Order.all.class)]
  raise ActiveRecord::Rollback
end
