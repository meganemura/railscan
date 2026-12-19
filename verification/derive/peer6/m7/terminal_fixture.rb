class Hidden
  def direct(x)
    result = x ? x : 1
    result = [1]
    result
  end
  def branch(x)
    result = x ? x : 1
    result = [1] if x
    result
  end
  def input(x)
    result = x ? x : 1
    result = [result]
    result
  end
  def literal(x)
    result = [x[0]]
    result
  end
  def nested(x)
    if x
      result = x ? x : 1
    end
    result = 2
    result
  end
  def capture(x)
    result = x ? x : 1
    save = -> { result = x }
    result = [1]
    save.call
    result
  end
end
