# frozen_string_literal: true

require "sigfactory"
require_relative "../../lib/sigfactory/scarp_project"
require "tmpdir"
require "prism"

module Inference
  # A second analysis of the receiver as a value in the same lexical
  # context. Only for closed straight-line fixtures with an untyped
  # result declaration. A positive answer alone cannot close dispatch.
  module ReceiverProbe
    Observation = Data.define(:body, :receiver) do
      def candidate
        body if receiver && !receiver.match?(/\b(?:untyped|top|bot|void)\b/) && body != "untyped"
      end
    end
    module_function

    def project(source)
      tree = Prism.parse(source)
      raise "invalid source" unless tree.success?
      replacements = []
      tree.value.breadth_first_search do |node|
        next unless node.is_a?(Prism::DefNode) && node.body.is_a?(Prism::StatementsNode)
        tail = node.body.body.last
        next unless tail.is_a?(Prism::CallNode) && tail.receiver && !tail.arguments &&
                    !tail.block && !tail.safe_navigation? && !tail.attribute_write?
        next if node.breadth_first_search { _1.is_a?(Prism::ReturnNode) || (_1.is_a?(Prism::DefNode) && _1 != node) }
        next unless tail.location.start_offset == tail.receiver.location.start_offset &&
                    tail.location.end_line == tail.receiver.location.end_line &&
                    tail.call_operator_loc&.slice == "."
        # A local read can already have lost an alternative. Probe
        # the last supplying RHS at its original evaluation point.
        value = tail.receiver
        previous = node.body.body[0...-1]
        while value.is_a?(Prism::LocalVariableReadNode)
          assignment = previous.pop
          unless assignment.is_a?(Prism::LocalVariableWriteNode) && assignment.name == value.name
            value = nil
            break
          end
          value = assignment.value
        end
        next unless value
        if value != tail.receiver
          replacements << [assignment.location.start_offset, value.location.start_offset]
        end
        replacements << [value.location.end_offset, tail.location.end_offset]
        false
      end
      text = source.dup.b
      replacements.each { |a, b| text[a...b] = text[a...b].gsub(/[^\r\n]/, " ") }
      text.force_encoding(source.encoding)
      raise "invalid probe" unless Prism.parse(text).success?
      text
    end

    def analyze(source, signature, checker)
      Dir.mktmpdir do |dir|
        Dir.mkdir("#{dir}/sig")
        Dir.mkdir("#{dir}/app")
        File.write("#{dir}/Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("#{dir}/sig/sample.rbs", signature)
        before, probes = [source, project(source)].map do |text|
          File.write("#{dir}/app/sample.rb", text)
          checker.new(dir).results(["app/sample.rb"]).group_by do |r|
            [r.path, r.line, r.owner, r.name, r.singleton]
          end
        end
        before.to_h do |key, entries|
          row = entries.first
          probe = probes.fetch(key, [])
          receiver = probe.first.body if probe.one? && entries.one? && row.body_text && probe.first.body_text &&
                                             row.body_text != probe.first.body_text
          [key, Observation.new(row.body, receiver)]
        end
      end
    end
  end
end
