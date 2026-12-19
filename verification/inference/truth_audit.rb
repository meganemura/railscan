# frozen_string_literal: true

# Count conditional results on locked source only. The optional extractor
# supplies a comparison set. No application is booted and no RBS is written.
require_relative "../dependencies/locked_files"
require_relative "truth_flow"
require_relative "string_exits"

module Inference
  class TruthAudit
    def initialize(comparison = nil)
      @comparison = comparison
      @counts = Hash.new(0)
      @candidates = []
      @reviewed = JSON.parse(File.read(MethodDigests::LOCK))
    end

    def file(gem, path, source)
      tree = Prism.parse(source)
      return unless tree.success?

      methods = MethodDigests.methods(source).to_h { [_1.range.begin, _1] }
      bytecode = nil
      tree.value.breadth_first_search do |node|
        next unless node.is_a?(Prism::DefNode)
        @counts[:definitions] += 1
        method = methods.fetch(node.location.start_offset)
        next unless method.digest
        exits = TruthFlow.analyze(node)
        next unless exits && !exits.empty?

        @counts[:analyzed] += 1
        if exits.one? && !exits.include?(:truthy)
          @counts[:single] += 1
          prior = @comparison&.extract(node, method.key, method.digest)
          next if Readers.infer(node, {}) || (prior && prior.terms.all? { _1 == exits.first })

          key = MethodDigests.key(gem.fetch(:id), path, method)
          reviewed = !!@reviewed.dig(key, "reviewed", method.digest)
          proof = nil
          if exits == ["::String"]
            bytecode ||= StringExits.new(source, path)
            proof = bytecode.proof(node)
          end
          @candidates << { key:, archive: gem.fetch(:sha256), digest: method.digest,
                           span: [method.range.begin, method.range.end], line: method.first,
                           result: exits.first, reviewed:, proof: }
        elsif exits.include?(:truthy) && (exits & TruthFlow::FALSEY).empty?
          @counts[:truthy_unknown] += 1
        elsif (exits - TruthFlow::FALSEY).empty?
          @counts[:falsey_unknown] += 1
        end
        false
      end
    end

    def report
      { counts: @counts, comparison: !@comparison.nil?, candidates: @candidates.sort_by { _1[:key] } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  cache, lock, extractor = ARGV
  require File.expand_path(extractor) if extractor
  audit = Inference::TruthAudit.new(extractor && ExitEquations)
  Inventory.packages(File.read(lock), cache).each do |gem|
    abort "unverified archive" unless gem[:sha256]
    Inventory.ruby_texts(File.join(cache, "#{gem.fetch(:id)}.gem")).each do |path, source|
      audit.file(gem, path, source) if path.start_with?("lib/")
    end
  end
  puts JSON.pretty_generate(audit.report)
end
