class ChildController < ExampleController
  def related
    index
  end

  def chained
    related
  end

  def independent
    index
    Order.where(id: 1)
  end

  def retained
    independent
  end
end
