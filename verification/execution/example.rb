class Box
  attr_reader :record
  def run(x) = (record || (@record = x))
end
