# frozen_string_literal: true

require "json"
require_relative "source_exits"

members = !!ARGV.delete("--members")
lock, cache, output, *names = ARGV
abort "expected lock, cache, new folder and gem names" if names.empty?
Dir.mkdir(output)
packages = Inventory.packages(File.read(lock), cache)
rows = []
refused = []
names.uniq.each do |name|
  package = packages.find { _1.fetch(:name) == name }
  abort "missing verified archive for #{name}" unless package && package[:sha256]
  id = package.fetch(:id)
  Inventory.ruby_texts(File.join(cache, "#{id}.gem")).each do |path, source|
    next unless path.start_with?("lib/")
    begin
      candidates = SourceExits.rows(source, members:)
    rescue SourceEncoding::Refused => e
      refused << { gem: id, path:, sha256: Digest::SHA256.hexdigest(source), reason: e.message }
      next
    end
    candidates.each do |row|
      rows << row.merge(gem: id, path:, archive_sha256: package[:sha256])
    end
  end
end
File.write(File.join(output, "refused.json"), JSON.pretty_generate(refused))
warn "#{refused.size} files refused" unless refused.empty?
abort "no candidates" if rows.empty?
File.write(File.join(output, "rows.json"), JSON.pretty_generate(rows))
puts rows.group_by { _1[:gem] }.transform_values(&:size)
