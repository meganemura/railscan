require "json"
class ReadbackProbe
  attr_reader :field
  def initialize(mode)
    @mode = mode
  end

  def selector
    other = @mode == :elsewhere ? self.class.new(:plain) : self
    other.instance_variable_set(:@field, 17) unless @mode == :plain
    self
  end

  def invalidate(value)
    @field = value
    selector
    @field = value if @mode == :restore
    false
  end

  def explain(value)
    invalidate(value)
    field
  end

  def explain_text = explain("input")
end

[:plain,:elsewhere,:alias,:restore].each do |mode|
  probe = ReadbackProbe.new(mode)
  raise unless probe.selector.equal?(probe)
  [nil,false,"input",Object.new].each do |value|
    result = probe.explain(value)
    raise unless mode == :alias ? result == 17 : result.equal?(value)
  end
  raise unless probe.explain_text == (mode == :alias ? 17 : "input")
end
good = %w[writeArg preserve]
bad = %w[writeArg unknown]
repair = %w[writeArg unknown writeArg]
c = {typeStable:true,sameCell:true,plainReader:true,exhaustive:true,paths:[good]}
rows = [c,c.merge(paths:[good,repair]),c.merge(paths:[bad]),c.merge(paths:[good,bad]),
        c.merge(paths:[]),c.merge(sameCell:false),c.merge(plainReader:false),c.merge(exhaustive:false),c.merge(typeStable:false)]
File.write("#{ARGV.fetch(0)}/readback.json", JSON.generate(rows))

probe = ReadbackProbe.new(:plain)
def probe.selector
  field << 17 if Array === field
  self
end
original = ["input"]
result = probe.explain(original)
raise unless result.equal?(original) && result == ["input",17]
raise unless probe.explain_text == "input"

programs = %w[pop reverse duplicate gap append restore reassign]
effects = programs.map do |op|
  probe = ReadbackProbe.new(:plain)
  probe.define_singleton_method(:selector) do
    snapshot = field.dup
    case op
    when "pop" then field.pop
    when "reverse" then field.reverse!
    when "duplicate" then field << field.first
    when "gap" then field[4] = field.first
    when "append" then field << 17
    when "restore" then field << 17; field.replace(snapshot)
    when "reassign" then field << 17; @field = snapshot
    end
    self
  end
  xs = ["one","two"]
  initial = xs.dup
  out = probe.explain(xs)
  expected = !%w[append gap reassign].include?(op)
  raise op unless (out.equal?(xs) && (out - initial).empty?) == expected
  case op
  when "restore" then ["arbitrary","restore"]
  when "gap","append","reassign" then ["arbitrary"]
  else ["restrict"]
  end
end
File.write("#{ARGV.fetch(0)}/array_ops.json", JSON.generate(effects))
