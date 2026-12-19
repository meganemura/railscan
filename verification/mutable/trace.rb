# frozen_string_literal: true

def tags(values)
  "[" + values.map { |v| { t: ".token", f: ".external", nil => ".nilValue", false => ".falseValue" }.fetch(v) }.join(",") + "]"
end

actions = {
  "" => ->(_) {},
  ".pop 1" => ->(a) { a.pop },
  ".splice 0 1 [.outside]" => ->(a) { a[0] = :f },
  ".deleteAt 0" => ->(a) { a.delete_at(0) },
  ".replace []" => ->(a) { a.clear },
  ".push .falsity" => ->(a) { a << false },
  ".splice 3 1 [.fresh true]" => ->(a) { a[3] = :t },
  ".push .outside,.pop 1" => ->(a) { a << :f; a.pop }
}
puts "import Trace\nopen Mutable Mutable.Trace Observer"
counts = Hash.new(0)
%i[each select find].product([[:t, :t], [:t, :f]], actions.keys, (0..3).to_a).each do |mode, input, edits, mask|
  a = input.dup
  ys = []
  events = []
  out = a.public_send(mode) do |v|
    i = ys.length
    ys << v
    action = i.zero? ? edits : ""
    hit = mask[i] == 1
    events << "([#{action}],#{hit})"
    (actions.fetch(action).call(a); hit)
  end
  zs = mode == :find ? [out] : out
  args = ".#{mode} 0 #{tags(input)} [#{events.join(',')}]"
  puts "example : replay #{args} = some (#{tags(ys)},#{tags(zs)}) := by decide +kernel"
  counts[[ys.uniq == [:t], zs.uniq == [:t]]] += 1
end
warn counts.inspect
