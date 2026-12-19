require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD", "").split(",")
evidence = "#{root}/concern_hosts.json"
rows = JSON.parse(File.read(evidence))
changes = []
rows.group_by { |r| r.fetch("name") }.each do |name, group|
  path = File.basename(group.first["site"].first, ".rb") + ".rbs"
  base = "tmp/pre-states/#{path}"
  text = File.read(base)
  start = text.index("interface ::#{name}::_Shared\n") or raise name
  owners = text[0...start].lines.last.scan(/::[A-Z]\w*/)
  raise name unless owners.sort == group.map { |r| "::" + r.fetch("owner") }.sort
  raise unless group.all? { |r| r.fetch("confirmed") }
  group.first.fetch("reader").each_key do |key|
    states = group.map { |r| r.fetch("reader").fetch(key) }
    next unless states.all? { |s| s.fetch("base").one? }
    types = states.flat_map { |s| s.values.flatten }.uniq
    core = types.map { |t| t.delete_suffix("?") }.uniq
    next unless core.one? && %w[::String ::Integer].include?(core.first)
    result = core.first + (types.any? { |t| t.end_with?("?") } ? "?" : "")
    active = !held.include?(key) && !owners.intersect?(held)
    changes << {name:, key:, owners:, result:, active:, pin: Digest::SHA256.file(base).hexdigest}
    next unless active
    signature = "  def #{key}: () -> #{result}\n"
    tail = text[start..]
    if tail.match?(/^  def #{Regexp.escape(key)}:/)
      tail.sub!("  def #{key}: () -> #{core.first}\n", signature) or raise
    else
      tail.insert(tail.index("\n") + 1, signature)
    end
    text[start..] = tail
  end
  File.write("#{root}/sig/sigfactory/#{path}", text)
end
File.write("#{root}/host_states.json", JSON.pretty_generate({changes:, proof: Digest::SHA256.file(evidence).hexdigest}))
