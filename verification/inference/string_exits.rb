# frozen_string_literal: true

# A second view of interpolation results. Compile source without loading
# the gem. Accept a leave only if the preceding instruction creates a
# string and no jump label can bypass that instruction.
module Inference
  class StringExits
    def initialize(source, path)
      @methods = Hash.new { |h, k| h[k] = [] }
      return unless defined?(RubyVM::InstructionSequence) && RubyVM::InstructionSequence.respond_to?(:compile_parsey)

      # Tar members arrive as binary. Ruby source defaults to UTF-8
      # unless the parser finds a magic encoding directive. Never
      # transcode: both parsers must refer to the same byte offsets.
      source = source.dup.force_encoding(Encoding::UTF_8) if source.encoding == Encoding::BINARY
      queue = [RubyVM::InstructionSequence.compile_parsey(source, path, path, 1)]
      queue.each do |iseq|
        iseq.each_child { queue << _1 }
        next if iseq == queue.first
        data = iseq.to_a
        next unless data[9] == :method && data[4][:parser] == :"parse.y"
        @methods[[data[5], data[4][:code_location]]] << data
      end
    rescue SyntaxError, ArgumentError
      @methods.clear
    end

    def frame(node)
      at = node.location
      span = [at.start_line, at.start_column, at.end_line, at.end_column]
      methods = @methods.fetch([node.name.to_s, span], [])
      return unless methods.one?

      code = methods.first
      return unless code[12] == [] # no rescue, ensure or block catch transfers
      code
    end

    def instructions(node)
      frame(node)&.fetch(13)
    end

    def proof(node)
      code = instructions(node) or return
      self.class.check(code)
    end

    def self.check(instructions)
      previous = nil
      leaves = []
      instructions.each_with_index do |entry, index|
        case entry
        when Integer then next
        when Symbol
          # Event metadata is transparent. A label is an alternate entry.
          previous = nil unless entry.to_s.start_with?("RUBY_EVENT_")
        when Array
          case entry.first
          when :leave
            return unless previous
            leaves << [index, previous.to_s]
          when :throw, :invokeblock, :defineclass, :definemethod, :definesmethod
            return
          end
          previous = case entry.first
                     when :concatstrings
                       :concat if entry[1].is_a?(Integer) && entry[1].positive?
                     when :putstring, :putchilledstring, :putobject
                       :literal if entry[1].instance_of?(String)
                     end
        else return
        end
      end
      leaves unless leaves.empty?
    end
  end
end
