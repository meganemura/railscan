# frozen_string_literal: true

require "sigfactory"
require "digest"
require "json"
dir,root,out = ARGV
root = File.realpath(root)
facts = File.binread("#{root}/.sigfactory/facts.json")
matches = Dir["#{dir}/*.raw"].sort.select do |raw|
  raise "changed capture" unless raw.end_with?("-#{Digest::SHA256.file(raw).hexdigest}.raw")
  Sigfactory::Facts.load(raw).to_json.b == facts
end
abort "no identical boot facts" if matches.empty?
sets = matches.map do |raw|
  data = JSON.parse(File.binread(raw.delete_suffix(".raw") + ".locations"))
  data.each_value do |file,line,sha|
    path = File.realpath(File.join(root,file))
    raise "changed #{file}" unless path.start_with?("#{root}/") && line.is_a?(Integer) &&
      line.positive? && Digest::SHA256.file(path).hexdigest == sha
  end
  data
end
abort "conflicting locations" unless sets.uniq.one?
File.open(out,"wx") { _1.puts JSON.generate(sets.first) }
puts JSON.generate(facts:Digest::SHA256.hexdigest(facts),captures:matches,locations:sets.first.size,
  output:Digest::SHA256.file(out).hexdigest)
