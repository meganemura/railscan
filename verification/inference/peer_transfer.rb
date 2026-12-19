# frozen_string_literal: true
require "json"
require "digest"
require "fileutils"

# Replay one-parameter refinements without replacing the peer's method table.
module PeerTransfer
  module_function
  def transfer(sig,row)
    before,after = row.values_at("before","after")
    prefix,old = before.split(" -> ").then { |parts| [parts[0...-1].join(" -> "),parts.last] }
    replacement,result = after.split(" -> ").then { |parts| [parts[0...-1].join(" -> "),parts.last] }
    raise "shape" unless prefix.include?("(untyped ") && replacement.include?("def ")
    lines = sig.lines.map(&:chomp).select { _1.start_with?(prefix.split(": (").first+": ") }
    raise "ambiguous" unless lines.one? && lines.first.start_with?(prefix+" -> ")
    current = lines.first.delete_prefix(prefix+" -> ")
    raise "conflict" unless current == old || (old == result && old == "untyped" && current == "bool")
    fresh = replacement+" -> "+(old == result ? current : result)
    [sig.sub(lines.first) { fresh },row.merge("before"=>lines.first,"after"=>fresh)]
  end

  def replay(bundle,boot,app,dir,out)
    raise "boot" unless Digest::SHA256.file(boot).hexdigest == bundle.fetch("boot")
    bundle.fetch("sources").each do |path,digest|
      raise path unless Digest::SHA256.file(File.join(app,path)).hexdigest == digest
    end
    files = {}
    rows = bundle.fetch("rows").map do |row|
      rel = row.fetch("origin").fetch("path").delete_prefix("app/models/").sub(/\.rb$/,".rbs")
      sig = files[rel] || File.read(File.join(dir,rel))
      raise "owner" unless sig.lines[1].start_with?("class ::#{row['key'].first} <")
      files[rel],proof = transfer(sig,row)
      proof
    end
    bundle.fetch("api").each do |name,src|
      dst = File.join(dir,name)
      raise "API conflict" if File.exist?(dst) && File.read(dst) != src
      files[name] = src
    end
    raise "exists" if File.exist?(out) || File.exist?(out+".json")
    files.each do |name,src|
      dest = File.join(out,name)
      FileUtils.mkdir_p(File.dirname(dest))
      File.write(dest,src)
    end
    File.write(out+".json",JSON.generate(bundle.merge("evidence"=>rows)))
  end
end
PeerTransfer.replay(JSON.parse(File.read(ARGV.shift)),*ARGV) if $PROGRAM_NAME == __FILE__
