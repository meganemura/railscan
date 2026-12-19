class ChildController
  def acknowledged
    head :ok
  end
  def either
    return acknowledged if request.get?
    related
  end
  def receipt
    acknowledged
  end
end
