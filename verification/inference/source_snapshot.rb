# frozen_string_literal: true

require "digest"
require "tmpdir"

# For fixtures with an independently enumerated Ruby source tree.
# This does not cover gem loading, autoload roots or generated templates.
class SourceSnapshot
  def initialize(root, inputs)
    @root = root
    @inputs = inputs.map(&:dup).freeze
    @baseline = read
    raise ArgumentError, "unreadable source" unless @baseline
  end

  def matches?(checked)
    names = checked.map(&:to_s)
    names.size == names.uniq.size && names.sort == @baseline.first && read == @baseline
  end

  private

  def read
    names = []
    Dir.glob("**/*", File::FNM_DOTMATCH, base: @root).each do |path|
      absolute = File.join(@root, path)
      return nil if File.symlink?(absolute)
      names << path if path.end_with?(".rb") && File.file?(absolute)
    end
    digests = (names + @inputs).sort.map do |path|
      [path, Digest::SHA256.file(File.join(@root, path)).hexdigest]
    end
    [names.sort, digests]
  rescue SystemCallError
    nil
  end
end

if $PROGRAM_NAME == __FILE__
  Dir.mktmpdir do |root|
    source = File.join(root, "app.rb")
    config = File.join(root, "Steepfile")
    other = File.join(root, ".other.rb")
    File.write(source, "class Cart; def pack(v) = v; end")
    File.write(config, "check")
    snapshot = SourceSnapshot.new(root, ["Steepfile"])
    checked = ["app.rb"]
    raise unless snapshot.matches?(checked)
    raise if snapshot.matches?([]) || snapshot.matches?(checked * 2)
    File.write(other, "class Cart; def pack(v) = 1; end")
    raise if snapshot.matches?(checked) || snapshot.matches?(checked + [".other.rb"])
    File.unlink(other)
    raise unless snapshot.matches?(checked)
    File.symlink(source, other)
    raise if snapshot.matches?(checked)
    File.unlink(other)
    File.write(config, "other")
    raise if snapshot.matches?(checked)
    File.write(config, "check")
    time = File.mtime(source)
    File.write(source, "class Cart; def pack(v) = 1; end")
    File.utime(time, time, source)
    raise if snapshot.matches?(checked)
    File.unlink(source)
    raise if snapshot.matches?(checked)
    puts "snapshot checks passed"
  end
end
