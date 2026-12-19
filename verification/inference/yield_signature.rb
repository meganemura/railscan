# frozen_string_literal: true
# Derive a method-wide relation from observed instantiations. A local
# proof excluding a nil guard must never erase it from the public result.
module YieldSignature
  module_function

  def derive(text, evidence, boot, source)
    raise "stale" unless evidence.all? { _1.fetch("boot") == boot && _1.fetch("source") == Digest::SHA256.hexdigest(source) }
    groups = evidence.group_by { _1.fetch("outer").values_at("host","selector") }
    hosts = groups.keys.map(&:first).uniq
    raise "scope" unless hosts.one? && text.lines.grep(/^class /).map { _1.split[1].delete_prefix("::") } == [hosts.first.delete_prefix("::")]
    groups.each_with_object({}) do |((host,name),rows),out|
      next unless rows.map { _1.fetch("yield_line") }.uniq.one?
      next unless rows.all? { _1.dig("outer","accepted") == host.delete_prefix("::") }
      head = /^(  (?:private )?def #{Regexp.escape(name)}: )(\([^()]*\)) \?\{ \(\?\) -> untyped \} -> untyped$/
      matches = text.lines.filter_map { head.match(_1) }
      next unless matches.one?
      before = matches.first
      next if before[2].match?(/\bResult\b/)
      nullable = rows.any? { _1.fetch("nullable") || !_1.fetch("skipped").nil? }
      tail = nullable ? "(Result | nil)" : "Result"
      after = "#{before[1]}[Result] #{before[2]} ?{ (self) -> Result } -> #{tail}"
      out[before[0]] = after
    end
  end
end
