require "sigfactory"
source = Struct.new(:children).new([])
rng = Random.new(1522)
2000.times do |trial|
  allow_nil = trial.even?
  cells = []
  state = Sigfactory::ReceiverPaths::YieldBuffer.new(source, allow_nil ? ["nil"] : [])
  50.times do |step|
    i = rng.rand(18)
    n = rng.rand(10)
    value = rng.rand(2) == 1
    case rng.rand(5)
    when 0
      cells.pop
      state.pop
    when 1
      cells.fill(value, i, n)
      state.splice(i,n,n,value)
    when 2
      cells << value
      state.write(value,true)
    else
      items = Array.new(rng.rand(6)) { rng.rand(2) == 1 }
      cells[i,n] = items
      state.splice(i,n,items.size,items)
    end
    raise [trial,step,cells,state.inspect].inspect unless cells.size == state.floor && state.unsafe? == (cells.any? || (!allow_nil && cells.include?(nil)))
  end
end
puts "100000 passed"
