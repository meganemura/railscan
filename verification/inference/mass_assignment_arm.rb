# frozen_string_literal: true
require "rbs"
require "fileutils"

# Isolated replay of the H9 :attributes signature shape on a saved API.
# Run with and without the input ledger to distinguish effects.
base, overlay, *methods = ARGV
raise unless File.file?("#{base}/action_controller/parameters.rbs")
methods.group_by { _1.split(".").first }.each do |owner, targets|
  raise unless /\A[A-Z][A-Za-z0-9]*\z/.match?(owner)
  name = owner.gsub(/([a-z])([A-Z])/, '\1_\2').downcase + ".rbs"
  path = File.join(overlay,name)
  src = File.read(File.exist?(path) ? path : File.join(base,name))
  edits = []
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.name.to_s == "::#{owner}"
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.kind == :singleton && [:new,:create,:create!].include?(m.name)
      next unless targets.include?("#{owner}.#{m.name}") && !m.overloading?
      tail = m.overloads.last.method_type
      marker = "(::Hash[::String, untyped] attributes)"
      next unless tail.location.source.start_with?(marker)
      signature = tail.location.source.sub(marker,"(::ActionController::Parameters attributes)")
      edits << [tail.location.end_pos,signature]
    end
  end
  raise "missing #{owner}" unless edits.size == targets.size
  edits.sort.reverse_each { |pos,sig| src.insert(pos,"\n    | #{sig}") }
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
