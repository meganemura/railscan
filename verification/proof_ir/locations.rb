# frozen_string_literal: true

# Cross-check the span using the parse.y compiler, never evaluating the code.
# Require its explicit parser tag. Default Ruby compilation can use Prism.
module Locations
  def self.index(source)
    require_relative "source_encoding"
    starts = [0]
    source.b.each_line { |line| starts << starts.last + line.bytesize }
    found = {}
    source, = SourceEncoding.read(source)
    queue = [RubyVM::InstructionSequence.compile_parsey(source)]
    queue.each do |iseq|
      iseq.each_child { |child| queue << child }
      data = iseq.to_a
      next unless data.fetch(9) == :method
      meta = data.fetch(4)
      raise "missing independent parser" unless meta.fetch(:parser) == :"parse.y"
      first, column, last, finish = meta.fetch(:code_location)
      key = [iseq.label, starts.fetch(first - 1) + column, starts.fetch(last - 1) + finish]
      raise "duplicate compiled span" if found.key?(key)
      found[key] = [first, last, data, source.byteslice(key[1]...key[2]).lines.first]
    end
    found
  rescue SyntaxError => e
    raise SourceEncoding::Refused, "parse.y rejected source (#{e.class})"
  end

  def self.confirm(index, row)
    first, last, data, header = index.fetch([row.fetch(:name), row.fetch(:start), row.fetch(:stop)]) do
      raise "no matching parse.y method span"
    end
    raise "wrong physical lines" unless (last == first || last >= first + 2) &&
      row.fetch(:exits).all? { _1.fetch(:line) == (last == first ? first : last - 1) }
    expected = [[], {}]
    if row.fetch(:argument)
      name = header[/\Adef [a-z_][a-z_0-9]*[?!]?[ (]([a-z_][a-z_0-9]*)/, 1]
      raise "missing binder" unless name
      expected = [[name.to_sym], { lead_num: 1 }]
    end
    raise "unexpected method frame" unless data[10, 2] == expected && data.fetch(12).empty?
    stream = data.fetch(13)
    ops = normalize(stream, row.fetch(:argument))
    if block_given?
      label, words = labelled(stream, row.fetch(:argument))
      yield label, words, data.fetch(10).first&.to_s&.bytes
    end
    ops
  end

  # Resolve VM labels into forward distances after erasing line and event
  # markers. Do not infer an instruction from the proposed source or exits.
  def self.normalize(stream, argument)
    labels = {}
    ops = []
    stream.each do |item|
      case item
      when Integer, :RUBY_EVENT_CALL, :RUBY_EVENT_LINE, :RUBY_EVENT_RETURN
        next
      when Symbol
        raise "unknown or duplicate label" unless item.to_s.match?(/\Alabel_\d+\z/) && !labels.key?(item)
        labels[item] = ops.size
      when Array then ops << item
      else raise "unknown bytecode metadata"
      end
    end
    ops.map.with_index do |op, pc|
      case op
      in [:branchif | :branchunless => kind, Symbol => label]
        distance = labels.fetch(label) - pc - 1
        raise "invalid branch" unless distance >= 0 && labels.fetch(label) < ops.size
        ".jumpIf #{kind == :branchif} #{distance}"
      else instruction(op, argument)
      end
    end
  end

  # Preserve the target and the label definition separately. Neither is
  # reconstructed from the distance in the normalized representation.
  def self.labelled(stream, argument)
    labels = []
    words = stream.filter_map do |item|
      case item
      when Integer, :RUBY_EVENT_CALL, :RUBY_EVENT_LINE, :RUBY_EVENT_RETURN
        next
      when Symbol
        labels << item.to_s.bytes
        ".mark #{item.to_s.bytes}"
      when Array
        case item
        in [:branchif, Symbol => target] then ".branchif #{target.to_s.bytes}"
        in [:branchunless, Symbol => target] then ".branchunless #{target.to_s.bytes}"
        else instruction(item, argument)
        end
      else raise "unknown token"
      end
    end
    raise "multiple labels" if labels.size > 1
    [labels.first || [], words]
  end

  def self.instruction(op, argument)
    case op
    in [:putobject, true] then ".push .yes"
    in [:putobject, false] then ".push .no"
    in [:putnil] then ".push .noneValue"
    in [:putself] then ".push .receiver"
    in [:getlocal_WC_0, 3] if argument then ".push .argument"
    in [:getinstancevariable, Symbol => name, Integer]
      ".push (.field #{name.to_s.bytes})"
    in [:dup] then ".dup"
    in [:pop] then ".pop"
    in [:leave] then ".leave"
    else raise "unsupported instruction #{op.first}"
    end
  end
end
