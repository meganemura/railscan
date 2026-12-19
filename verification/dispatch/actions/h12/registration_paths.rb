require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD", "").split(",")
rows = []
{
  "active_record/base" => /self\.(?:after|before|around)_(?:create|save|update|destroy|find|initialize|touch)/,
  "active_model/validations/class_methods" => /validate/,
  "active_model/validations/callbacks/class_methods" => /(?:before|after)_validation/
}.each do |path, pattern|
  file = "tmp/pre-registration/#{path}.rbs"
  pin = Digest::SHA256.file(file).hexdigest
  rbs = File.read(file).gsub(/^(  def (#{pattern}): .* -> )untyped$/) do |line|
    prefix, selector = $1, $2
    deps = ["set_callback", "__update_callbacks", "descendants", "array_reverse_each", "#{path}:#{selector}"]
    active = !deps.intersect?(held)
    rows << {path:, pin:, selector:, deps:, active:, phase: "registration", execution: "unresolved"}
    next line unless active
    first = prefix + "::Array[::Class]"
    next first if held.include?("symbol_filter")
    symbol = first.sub(/\A  def [^:]+: /, "    | ").sub(/\(\*\^.*? args,/, "(::Symbol filter, *::Symbol args,")
    raise selector unless symbol.include?("::Symbol filter")
    rows.last[:symbol_needs] = deps + ["symbol_filter"]
    first + "\n" + symbol
  end
  raise path unless rows.any? { |r| r[:path] == path }
  File.write("#{root}/sig/sigfactory/#{path}.rbs", rbs)
end
File.write("#{root}/registration_paths.json", JSON.pretty_generate(rows))
p rows.count { |r| r[:active] }
