require "digest"
require "json"
root = ARGV.fetch(0)
dir = "#{root}/sig/sigfactory"
src = "tmp/pre-spawn41/query_methods.rbs"
query = File.read(src)
held = ENV.fetch("HOLD", "").split(",")
evidence = []
%w[limit! offset! distinct! order! joins! where!].each do |name|
  line = query.lines.find { |l| l.start_with?("  def #{name}: ") } or raise
  needs = ["mutation", name]
  next if needs.intersect?(held)
  query.sub!(line, line.sub(/untyped$/, "self"))
  evidence << {name:, needs:, effect: "receiver", result: "self"}
end
File.write("#{dir}/active_record/query_methods.rbs", query)
out = +""
report = "#{root}/sliced.json"
calls = JSON.parse(File.read(report))["files"].flat_map { |f| Array(f["calls"]) }
calls.group_by { |c| c["receiver_type"] }.each do |owner, sites|
  next unless owner&.match?(/\A::\w+::ActiveRecord_Relation\z/)
  body = +""
  %w[limit offset distinct].each do |name|
    found = sites.select { |c| c["method_decls"] == ["::ActiveRecord::QueryMethods##{name}"] }
    next if found.empty?
    needs = ["spawn", owner, name, "#{name}!", "mutation", "same_model", "no_proxy"]
    next if needs.intersect?(held)
    line = query.lines.find { |l| l.start_with?("  def #{name}: ") } or raise
    body << line.sub(/untyped$/, owner)
    evidence << {name:, needs:, effect: "spawned relation", result: owner}
  end
  out << "class #{owner}\n#{body}end\n" unless body.empty?
end
File.write("#{dir}/_spawn41.rbs", out)
File.write("#{root}/spawn41.json", JSON.pretty_generate({evidence:, pins: [src,report].map { |p| Digest::SHA256.file(p).hexdigest }}))
