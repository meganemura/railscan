require "json"
require "digest"
root = ARGV.fetch(0)
dir = "#{root}/sig/sigfactory"
held = ENV.fetch("HOLD", "").split(",")
pins = {"models/short_id"=>"ee84955c6c8cb0496c3ec1b8328a8f12d59bc1aff57afd05b2ea61c1d1ce22bb",
        "models/tag"=>"6279d68ff158e43adf37a2f6050c1d34b742552c3144c40d07de3cd9c786516f",
        "helpers/application_helper"=>"fe1e8010470fe0417487bcf12b3d24187d8f7fec2b9e086a915f8eb6334e32fb"}
pins.each { |file,h| raise unless Digest::SHA256.file("#{root}/app/#{file}.rb").hexdigest == h }
raise unless File.read("#{dir}/utils.rbs").match?(/^  def self\.random_str: .* -> ::String$/)
fresh = %w[random_str downcase]
rules = [
  ["application_helper","user_token_link","(::String | T)",%w[unchanged_argument string_interpolation]],
  ["tag","can_be_applied_by?","bool",%w[standard_negation normal_try]],
  ["short_id/candidate_id","valid?","bool",%w[standard_negation]],
  ["short_id/candidate_id","generate_id","::String",fresh],
  ["short_id","generate","::String",fresh + %w[fresh_candidate stable_id no_escape_to_exists no_break stable_to_s]]
]
rows = []
rules.group_by(&:first).each do |file, group|
  src = "tmp/pre-exits41/#{file}.rbs"
  text = File.read(src)
  group.each do |_, key, type, needs|
    active = !held.intersect?(needs)
    match = /^  def #{Regexp.escape(key)}: .* -> untyped$/
    raise unless text.scan(match).one?
    if active
      text.sub!(match) do |line|
        line = line.sub("(untyped url)", "[T] (T url)") if type.include?("| T")
        line.sub(/untyped$/, type)
      end
    end
    rows << {file:, key:, type:, needs:, active:, baseline: Digest::SHA256.file(src).hexdigest}
  end
  File.write("#{dir}/#{file}.rbs", text)
end
File.write("#{root}/exits41-proof.json", JSON.pretty_generate({pins:, rows:}))
