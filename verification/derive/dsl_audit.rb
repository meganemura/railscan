# frozen_string_literal: true
require_relative "inventory"

root,dir = ARGV
prior = nil
aligned = {}
%w[scarp steep].each do |reader|
  read = ->(name) { JSON.parse(File.read("#{dir}/#{reader}-#{name}.json")) }
  reports = [read.call("norm").first,read.call("tuple").first,*read.call("focus")]
  raise unless reports.size == 6
  base = nil
  reports.each_with_index do |r,i|
    rows = Inventory.measure(root,r.fetch("dir"))
    slots = rows.map { _1.values_at(:key,:site,:types) }
    prior ||= slots
    raise unless prior == slots
    puts Inventory.summary(rows).inspect if i.zero?
    calls = r.fetch("calls")
    all = calls.to_h { |k,t,d| [k,[t,d]] }
    base ||= all
    raise unless calls.size == 314 && all.size == calls.size && base.keys.tally == all.keys.tally
    typed = all.keys.select { all[_1][0] == "typed" }
    old = base.keys.select { base[_1][0] == "typed" }
    raise unless (old-typed).empty? && typed.size == [302,302,312,312,313,314].fetch(i)
    counts = all.keys.map { _1.values_at(0,1,3) }.tally
    cross = all.keys.to_h do |k|
      short = k.values_at(0,1,3)
      [counts[short] == 1 ? short : k,typed.include?(k)]
    end
    aligned[i] ||= cross
    raise unless cross.size == 314 && cross == aligned[i]
    changes = old.reject { base[_1] == all[_1] }
    puts JSON.generate(reader:reader,stage:i,typed:typed.size,notes:r["entries"].size,
      added:(typed-old).map(&:last),drift:changes.map { [_1.last,base[_1].last,all[_1].last] })
  end
end
