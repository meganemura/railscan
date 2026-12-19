# frozen_string_literal: true
require "digest"
require_relative "compare_boot_edits"

# Resolve an intersection only, not all rows of the other stage.
left_path,stage_path,full,out = ARGV
left,stage = [left_path,stage_path].map { JSON.parse(File.read(_1)) }
boot = Digest::SHA256.file(File.join(full,"facts.json")).hexdigest
raise "wrong facts" unless left.fetch("boot") == boot && stage.fetch("boot") == boot
keys = left.fetch("rows").map { _1.fetch("key") }
pending = []
seen = 0
common = []
stage.fetch("stages").each_with_index do |s,i|
  s.fetch("files").each do |file,_,_,edits|
    raise file unless file.match?(%r{\A[a-zA-Z0-9_/]+\.rbs\z}) && !file.start_with?("/")
    original = File.read(File.join(full,"sig/sigfactory",file))
    declarations = RBS::Parser.parse_signature(original).last
    edits.each do |line,before,after|
      seen += 1
      match = before.match(/\bdef (self\.)?([^\s:]+): /)
      unless match
        pending << [i,file,line]
        next
      end
      candidates = keys.select { |_,kind,name| name == match[2] && kind == (match[1] ? "singleton" : "instance") }
      next if candidates.empty?
      exact = declarations.flat_map do |decl|
        next [] unless decl.respond_to?(:members)
        decl.members.grep(RBS::AST::Members::MethodDefinition).filter_map do |member|
          key = [decl.name.to_s.delete_prefix("::"),member.kind.to_s,member.name.to_s]
          key if candidates.include?(key) && member.location.source.strip == before.strip
        end
      end
      if !exact.one? || !after.start_with?(before[0...match.end(0)])
        pending << [i,file,line]
        next
      end
      common << {"key"=>exact.first,"before"=>before[match.end(0)..].strip,"after"=>after[match.end(0)..].strip}
    end
  end
end
comparison = CompareBootEdits.compare(left,{"boot"=>boot,"rows"=>common}).reject { _1[:state]=="left_only" }
p [seen,pending,comparison.map { [_1[:key],_1[:state]] }]
File.write(out,JSON.pretty_generate({boot:,seen:,pending:,comparison:}))
