require "json"
require "digest"
require "rbs"
dir, root = ARGV
manifest = JSON.load_file("#{dir}/assoc_chain_sources.json")
rows = RBS::Parser.parse_signature(File.read("#{dir}/assoc_chain0.rbs")).last.flat_map do |c|
  c.members.map { |m| [[c.name.to_s,m.kind.to_s,m.name.to_s],m] }
end.to_h
%w[saved querychecked].zip(%w[
  87a1957f1ad6573ff8f1c1016ad8d4270b601f0e645fa108cf58216db59a0b3e
  05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863
]).each do |stage, sha|
  file = "#{root}/#{stage}/actual.json"
  raise unless Digest::SHA256.file(file).hexdigest == sha
  slots = JSON.load_file(file)
  slots[977][1] = nil
  before = slots.count(&:last)
  manifest.each do |i, keys, _, _|
    fn = rows.fetch(JSON.parse(keys.first).first).overloads.fetch(0).method_type.type
    types = fn.required_positionals.map { |p| p.type.to_s } + [fn.return_type.to_s.sub(/\?$/, " | nil")]
    raise unless keys.size == types.size
    keys.zip(types).each_with_index do |(key,t), j|
      row = slots.fetch(i - keys.size + 1 + j)
      raise row.inspect unless row.first == key && (!row.last || row.last == t)
      row[1] = t
    end
  end
  groups = slots.group_by { |k,_| JSON.parse(k).take(4) }
  raise unless groups.size == 769 && !slots[977].last && slots.size == 1143
  p [stage,before,slots.count(&:last),groups.values.map { |g| g.all?(&:last) ? :full : g.any?(&:last) ? :partial : :missing }.tally]
end
