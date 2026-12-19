# frozen_string_literal: true

# Re-open each archive, recompile the enclosing file, and supply the whole
# instruction stream to Lean. A list of success positions cannot establish
# that every ordinary exit was included.
require "tmpdir"
require_relative "../dependencies/locked_files"
require_relative "string_exits"
require_relative "truth_flow"

module Inference
  module StringCertificates
    module_function

    def tape(code)
      code.filter_map do |op|
        case op
        when Integer then next
        when Symbol
          next if op.to_s.start_with?("RUBY_EVENT_")
          ".label"
        when Array
          case op.first
          when :leave then ".leave"
          when :putstring, :putobject, :putchilledstring
            op[1].instance_of?(String) ? ".make" : ".other"
          when :concatstrings
            op[1].is_a?(Integer) && op[1].positive? ? ".make" : ".other"
          when :throw, :invokeblock, :defineclass, :definemethod, :definesmethod
            raise "unsupported control transfer"
          else ".other"
          end
        else raise "unknown instruction form"
        end
      end
    end

    def render(rows, lock, cache)
      raise "empty evidence" if rows.empty?
      packages = Inventory.packages(lock, cache).select { _1[:sha256] }.to_h { [_1.fetch(:name), _1] }
      seen = Set.new
      lines = ["open Sigfactory.StringExits"]
      rows.group_by { _1.fetch(:key).split(" ", 3).take(2) }.each do |(name, path), group|
        package = packages.fetch(name)
        source = Inventory.ruby_texts(File.join(cache, "#{package.fetch(:id)}.gem")).fetch(path)
        program = Prism.parse(source)
        raise "unread file" unless program.success?
        methods = MethodDigests.methods(source).group_by { MethodDigests.key(package.fetch(:id), path, _1) }
        bytecode = StringExits.new(source, path)
        group.each do |row|
          key = row.fetch(:key)
          raise "duplicate or stale definition" unless seen.add?(key) && methods.fetch(key).one?
          method = methods[key].first
          raise "wrong subject" unless row[:archive] == package.fetch(:sha256) &&
            method.digest && row[:digest] == method.digest && row[:result] == "::String" &&
            row[:line].eql?(method.first) && row[:span].eql?([method.range.begin, method.range.end])

          node = program.value.breadth_first_search do |item|
            item.is_a?(Prism::DefNode) && item.location.start_offset == method.range.begin
          end
          raise "source no longer proves String" unless node && TruthFlow.analyze(node) == ["::String"]
          code = bytecode.instructions(node)
          raise "missing or altered exits" unless code && row[:proof] && row[:proof].eql?(StringExits.check(code))
          id = seen.size
          lines << "def tape_#{id} : List Op := [#{tape(code).join(', ')}]"
          lines << "theorem normal_#{id} {tail : List Op} {v : Bool} " \
                   "(h : Arrive tape_#{id} (.leave :: tail) v) : v = true := sound (by decide +kernel) h"
        end
      end
      lines.join("\n")
    end

    def verify(rows, lock, cache)
      text = render(rows, lock, cache)
      Dir.mktmpdir do |dir|
        path = File.join(dir, "Check.lean")
        File.write(path, File.read(File.join(__dir__, "StringExits.lean")) + "\n" + text + "\n")
        system("lean", path, exception: true)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  cache, lock, evidence = ARGV
  rows = JSON.parse(File.read(evidence), symbolize_names: true).fetch(:candidates).select { _1.fetch(:proof) }
  Inference::StringCertificates.verify(rows, File.read(lock), cache)
  puts "Checked #{rows.size} conditional definitions"
end
