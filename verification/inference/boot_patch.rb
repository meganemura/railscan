# frozen_string_literal: true
require "json"
require "rbs"
require "fileutils"
base,delta,out = ARGV
changes = JSON.parse(File.read("#{delta}/evidence.json")).fetch("evidence").to_h { [_1.fetch("key"),_1] }
Dir.mkdir(out)
Dir["#{base}/**/*.rbs"].each do |path|
  text = File.read(path)
  edits = []
  RBS::Parser.parse_signature(text).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |method|
      key = [decl.name.to_s.delete_prefix("::"),method.kind.to_s,method.name.to_s]
      entry = changes.delete(key)
      next unless entry
      raise "open overload #{key.inspect}" if method.overloading?
      original = method.overloads.fetch(0).method_type
      raise unless original.to_s == entry["before"] && method.overloads.one?
      edits << [original.location,entry["after"]]
    end
  end
  next if edits.empty?
  edits.reverse_each do |loc,value|
    raise unless text[loc.start_pos...loc.end_pos] == loc.source
    text[loc.start_pos...loc.end_pos] = value
  end
  RBS::Parser.parse_signature(text)
  dest = path.sub(base,out)
  FileUtils.mkdir_p(File.dirname(dest))
  File.write(dest,text)
end
raise changes.keys.inspect unless changes.empty?
