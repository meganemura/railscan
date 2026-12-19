require_relative "dirty_read"

dir, root = ARGV
jobs = JSON.load_file("#{dir}/jobs.json")
extra = decode(File.read("#{dir}/job.rbs"))
ids = nil
%w[saved querychecked].zip(%w[
  87a1957f1ad6573ff8f1c1016ad8d4270b601f0e645fa108cf58216db59a0b3e
  05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863
]).each do |stage, digest|
  file = "#{root}/#{stage}/actual.json"
  raise unless Digest::SHA256.file(file).hexdigest == digest
  rows = JSON.load_file(file)
  ids ||= rows.map(&:first)
  raise unless ids.size == 1143 && ids == rows.map(&:first)
  rows[977][1] = nil
  before = rows.count(&:last)
  text = File.read("#{root}/#{stage}/candidate.rbs")
  methods = decode(text)
  jobs.zip([535,956],extra).each do |job, index, member|
    key, path, sha, site, slot = JSON.parse(rows[index][0])
    raise unless key == ["::#{job["owner"]}", "instance", job["name"]] &&
      [path, sha, site.first, slot] == job.values_at("path","sha","line") + [0]
    type = member.last.fetch(0).delete_prefix("() -> (").delete_suffix(")")
    if stage == "saved"
      raise if rows[index][1] || methods.any? { |m| m.take(3) == member.take(3) }
    else
      raise unless rows[index][1] == type && methods.count(member) == 1
    end
    rows[index][1] = type
  end
  raise if rows[977][1]
  definitions = rows.group_by { |key, _| JSON.parse(key).take(4) }
  raise unless definitions.size == 769
  p [stage, before, rows.count(&:last), definitions.values.map { |a|
    a.all?(&:last) ? :full : a.any?(&:last) ? :partial : :missing
  }.tally]
end
