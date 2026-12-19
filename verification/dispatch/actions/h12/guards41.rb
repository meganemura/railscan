require "json"
require "digest"
out = ARGV.fetch(0)
held = ENV.fetch("HOLD", "").split(",")
rules = [
  ["active_record/attribute_methods", "has_attribute?", "bool", %w[attribute_set key_query]],
  ["string", "parameterize", "::String", %w[inflector transliteration]],
  ["action_dispatch/request", "xhr?", "bool", %w[request_header regexp_match xhr_alias]],
  ["action_dispatch/request", "xml_http_request?", "bool", %w[request_header regexp_match xml_entry]],
  ["action_dispatch/request", "remote_ip", "::String", %w[request_header ip_string remote_cache]],
  ["active_model/errors", "full_messages", "::Array[::String]", %w[standard_error string_messages]]
]
rows = []
rules.group_by(&:first).each do |path, group|
  source = "tmp/pre-guards41/#{path}.rbs"
  rbs = File.read(source)
  group.each do |_, name, type, needs|
    active = !needs.intersect?(held)
    if active
      pattern = /^(  def #{Regexp.escape(name)}: .* -> )untyped$/
      raise path unless rbs.scan(pattern).one?
      rbs.sub!(pattern) { $1 + type }
    end
    rows << {path:, name:, type:, needs:, active:, pin: Digest::SHA256.file(source).hexdigest}
  end
  File.write("#{out}/sig/sigfactory/#{path}.rbs", rbs)
end
File.write("#{out}/guard_paths.json", JSON.pretty_generate(rows))
