# frozen_string_literal: true

# Closed templates only, mirroring 1523 ElementOriginTest.test_padded_inputs.
class First; end
class Second; end

def observe(code)
  a = [First.new]
  b = a
  eval(code, binding)
  a.map { |v| { First => ".token", Second => ".external", NilClass => ".nilValue", FalseClass => ".falseValue" }.fetch(v.class) }
end

puts "import Recovery\nopen Mutable Observer"
counts = Hash.new(0)
values = %w[First.new Second.new false nil]
(0..3).to_a.product(%w[a b], values, (0..3).to_a).each do |i, dst, value, pops|
  tag = %w[.token .external .falseValue .nilValue].fetch(values.index(value))
  origin = [".fresh true", ".fresh false", ".falsity", ".null"].fetch(values.index(value))
  ["[#{i}]=#{value}", "[#{i},0]=[#{value}]", ".insert(#{i},#{value})",
   ".fill(#{value},#{i},1)", ".fill(#{value},#{i},0)", "[#{i},1]=[]"].each_with_index do |suffix, j|
    before = observe(dst + suffix)
    after = observe(dst + suffix + "; a.pop" * pops)
    ok = after.uniq == [".token"]
    counts[after.empty? ? :empty : ok ? :keep : :mixed_or_wrong] += 1
    counts[:recovered] += 1 if ok && before.uniq != [".token"]
    r = [1, 0, 0, 1, 0, 1].fetch(j)
    ops = "[.copy true false, .edit #{dst == 'b'} (.splice #{i} #{r} [#{origin if j < 4}]), .edit false (.pop #{pops})]"
    puts "example : final #{ops} = [#{after.join(',')}] ∧ retain #{ops} = #{ok} ∧ " \
         "compact [.token] #{i} #{r} [#{tag if j < 4}] #{pops} = #{ok} := by decide +kernel"
  end
end
warn counts.inspect
{
  "a[1]=(b.pop; First.new)" => ".edit true (.pop 1), .edit false (.splice 1 1 [.fresh true])",
  "a[1]=(a=[]; First.new)" => ".alloc false [], .edit true (.splice 1 1 [.fresh true])"
}.each do |code, ops|
  puts "example : final [.copy true false, #{ops}] = [#{observe(code).join(',')}] := by decide +kernel"
end
