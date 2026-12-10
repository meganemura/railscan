# frozen_string_literal: true
# rbs_inline: enabled

require "digest"

module Railscan
  # The files whose change can change the facts, each with its digest, read
  # from the app root. Reflect requires this file inside the app process, so it
  # loads nothing but Digest.
  Inputs = Data.define(
    :digest, #: String
    :files #: Hash[String, String]
  )

  class Inputs
    # The schema, the model files, the type declarations, and the gems: a
    # change outside these cannot change what Reflect reads.
    PATTERNS = [
      "Gemfile.lock",
      "db/schema.rb", "db/*_schema.rb", "db/structure.sql", "db/*_structure.sql",
      "app/models/**/*.rb",
      "config/railscan.rb"
    ].freeze #: Array[String]

    # @rbs root: String
    #: (String) -> Inputs
    def self.read(root)
      paths = PATTERNS.flat_map { Dir.glob(_1, base: root) }.uniq.sort
      files = paths.to_h { [_1, Digest::SHA256.file(File.join(root, _1)).hexdigest] }
      new(digest: digest_of(files), files: files)
    end

    # @rbs files: Hash[String, String]
    #: (Hash[String, String]) -> String
    def self.digest_of(files)
      Digest::SHA256.hexdigest(files.sort.map { |path, sha| "#{path}\0#{sha}\n" }.join)
    end

    # The first file, in path order, that the two disagree on: changed,
    # added, or removed. nil when they agree.
    # @rbs other: Inputs
    #: (Inputs) -> String?
    def changed_since(other)
      (files.keys | other.files.keys).sort.find { files[_1] != other.files[_1] }
    end

    #: () -> Hash[Symbol, untyped]
    def to_h = { digest: digest, files: files }
  end
end
