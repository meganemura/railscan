# frozen_string_literal: true

# Keep the same definitions and all other transfers. Compare treating
# short circuits as opaque with following the actual Ruby operand.
require_relative "local_flow"
require_relative "local_exits"
require_relative "../dependencies/locked_files"

module Inference
  module ShortCircuitAudit
    class Opaque
      include TruthFlow
      public :analyze

      def visit(node)
        case node
        when Prism::OrNode, Prism::AndNode, Prism::LocalVariableOrWriteNode,
             Prism::InstanceVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
             Prism::InstanceVariableAndWriteNode
          throw :unsupported if escape?(node)
          Flow.new(UNKNOWN, [])
        else super
        end
      end
    end

    def self.classify(values)
      return :unavailable unless values && !values.empty?
      return :single if values.one? && !values.include?(:truthy)
      return :truthy if (values & TruthFlow::FALSEY).empty?
      return :falsey if (values - TruthFlow::FALSEY).empty?
      :mixed
    end

    def self.scan(lock, cache, baseline: Opaque.new, candidate: TruthFlow)
      changes = []
      counts = Hash.new(0)
      Inventory.packages(lock, cache).each do |gem|
        abort "unverified archive" unless gem[:sha256]
        Inventory.ruby_texts(File.join(cache, "#{gem.fetch(:id)}.gem")).each do |path, source|
          next unless path.start_with?("lib/")

          tree = Prism.parse(source)
          next unless tree.success?
          bytecode = nil
          methods = MethodDigests.methods(source).to_h { [_1.range.begin, _1] }
          tree.value.breadth_first_search do |node|
            next unless node.is_a?(Prism::DefNode)
            method = methods.fetch(node.location.start_offset)
            before = baseline.analyze(node) if method.digest
            after = candidate.analyze(node) if method.digest
            transition = "#{classify(before)} -> #{classify(after)}"
            counts[transition] += 1
            next if classify(before) == classify(after)
            change = { key: MethodDigests.key(gem[:id], path, method), digest: method.digest,
                         line: method.first, transition:, before:, after: }
            if candidate.is_a?(LocalFlow) && classify(after) == :single
              bytecode ||= StringExits.new(source, path)
              answer = LocalExits.new.solve(bytecode.frame(node))
              change[:checked] = !!(answer&.settled? && answer.values == after.to_set)
              change[:archive] = gem.fetch(:sha256)
              change[:span] = [method.range.begin, method.range.end]
            end
            changes << change
            false
          end
        end
      end
      { counts:, changes: }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  cache, lock, mode = ARGV
  options = case mode
            when nil then {}
            when "locals" then { baseline: Inference::TruthFlow, candidate: Inference::LocalFlow.new }
            else abort "unknown comparison"
            end
  puts JSON.pretty_generate(Inference::ShortCircuitAudit.scan(File.read(lock), cache, **options))
end
