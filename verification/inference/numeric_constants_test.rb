require_relative "numeric_constants"
src = "module A; STEP=1; EPS=1e-6; WAIT=5.seconds; end"
mod = Prism.parse(src).value.statements.body.first
raise unless mod.body.body.map { NumericConstants.literal(_1.value) } == ["::Integer","::Float",nil]
["A::STEP = 2","STEP += 1","STEP,OTHER = 1,2","STEP ||= 3"].each do |second|
  w = NumericConstants.index("a.rb"=>src,"b.rb"=>second)
  raise unless w.fetch(:STEP).size==2 && w.fetch(:EPS).one?
end
