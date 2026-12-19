require "tmpdir"
require_relative "lower"
require "open3"
root, output = ARGV
stored = JSON.parse(File.read(File.join(output, "rows.json")))
# Reparse from disk, including identities and unsupported rows.
Dir.mktmpdir do |fresh|
  Inventory.measure(root,fresh,Lower.method(:compile))
  %w[files rows stats].each do |name|
    abort "changed #{name}" unless FileUtils.compare_file("#{output}/#{name}.json","#{fresh}/#{name}.json")
  end
end
ir = stored.filter_map { |r| r["ir"] }
out,ok = Open3.capture2("lean","--run","Audit.lean",stdin_data: ir.map(&:to_json).join("\n")+"\n")
abort out unless ok.success? && out.strip == ir.size.to_s
puts "#{out.strip} checked IRs"
