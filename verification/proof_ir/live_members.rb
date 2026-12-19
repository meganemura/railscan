# frozen_string_literal: true

# Compare a verified build artifact with an already booted application.
# Do not autoload owners, invoke methods, or turn the snapshot into RBS.
require "digest/sha2"
require "json"
require_relative "locations"

module LiveMembers
  FILES = {
    "loaded_exits.rb" => "97b640024208ef93734bbf0dbf5c28a968265d49e55a16bb6082d5ba3fe93584",
    "loaded_exit_audit.rb" => "dff5f99ccc33b5ea6d3bc3be3762a0ca0d37607f17bf8343383d5a0552acd7a9"
  }.freeze

  def self.reader(folder)
    FILES.each do |file, digest|
      raise "unexpected reader" unless Digest::SHA256.file(File.join(folder, file)).hexdigest == digest
    end
    require File.expand_path("loaded_exit_audit.rb", folder)
  end

  def self.compare(root, row, before)
    return :invalidated unless before && root.equal?(before.root) && LoadedExits.current?(before)
    return :wrong_owner unless before.method.owner.equal?(root)
    return :not_public unless before.visibility == :public
    data = before.code.to_a
    return :unsupported unless LoadedExits.decode(before)
    return :binder_changed unless data.fetch(10).first&.to_s&.bytes == row.fetch("binder")
    _, words = Locations.labelled(data.fetch(13), row.fetch("argument"))
    return :words_changed unless words == row.fetch("words")
    LoadedExits.current?(before) ? :public_match : :invalidated
  end

  # expected must come from the independent replay log. The evidence
  # is data only. Never accept a checksum supplied inside that data.
  def self.verified(payload, expected)
    raise "snapshot does not match replay" unless Digest::SHA256.hexdigest(payload) == expected
    rows = JSON.parse(payload)
    raise "empty snapshot" unless rows.is_a?(Array) && !rows.empty?
    run(rows).merge(snapshot_sha256: expected)
  end

  def self.run(rows)
    owners = rows.map { _1.fetch("key").split("#", 2).first }
    entries = rows.each_with_index.map do |row, i|
      root = LoadedExitAudit.loaded(owners[i])
      LoadedExits.capture(root, row.fetch("name").to_sym) if root
    end
    audit = LoadedExitAudit.run(rows)
    audit.fetch(:results).each_with_index do |check, i|
      row = rows.fetch(i)
      check[:candidate] = row.key?("member")
      next unless check.fetch(:status) == :matched
      root = LoadedExitAudit.loaded(owners[i])
      check[:status] = compare(root, row, entries[i])
    end
    audit[:counts] = audit[:results].map { _1[:status] }.tally
    audit[:candidates] = audit[:results].select { _1[:candidate] }.map { _1[:status] }.tally
    audit
  end
end

if $PROGRAM_NAME == __FILE__
  LiveMembers.reader(ARGV.fetch(0))
  puts JSON.pretty_generate(LiveMembers.verified(File.binread(ARGV.fetch(1)), ARGV.fetch(2)))
end
