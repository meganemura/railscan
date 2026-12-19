class DispatchProbe
  def self.direct = DeliveryStatus.delivered?("fixed")

  def self.guarded(value)
    raise ArgumentError unless value.instance_of?(String)
    DeliveryStatus.delivered?(value)
  end

  def self.absent
    DeliveryStatus.delivered?("fixed")
  rescue ActiveRecord::RecordNotFound
    nil
  end

  def self.optional(flag)
    return nil unless flag
    DeliveryStatus.delivered?("fixed")
  end

  def self.choose(flag)
    number = flag ? "first" : "second"
    DeliveryStatus.delivered?(number)
  end

  def self.mixed(flag, external)
    number = flag ? "fixed" : external
    DeliveryStatus.delivered?(number)
  end

  def self.rebound(value)
    value = "fixed"
    DeliveryStatus.delivered?(value)
  end

  def self.ignored
    DeliveryStatus.delivered?("fixed")
  ensure
    nil
  end
end
