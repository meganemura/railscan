# frozen_string_literal: true
require_relative "record_cells"

module FreshRecord
  module_function

  # Specialize the result of one uninterrupted construction/read.
  # Do not lift the argument of a single new to the class declaration.
  def project(source,partial,entry)
    row = partial[:row]
    return unless entry[:boot] == partial[:boot] && entry[:standard] && entry[:stable] && entry[:exact] &&
      row[:source] == Digest::SHA256.hexdigest(source)
    cls = Prism.parse(source).value.statements.body.first
    methods = cls.body.body.grep(Prism::DefNode)
    return if methods.any? { _1.name == :new }
    init = methods.select { !_1.receiver && _1.name == :initialize }
    return unless init.one? && Prism::StatementsNode === init.first.body
    params = init.first.parameters
    return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds &&
      Prism::RequiredParameterNode === params.requireds.first
    writes = init.first.body.body
    return unless writes.all? do |n|
      Prism::InstanceVariableWriteNode === n &&
        ([Prism::SymbolNode,Prism::IntegerNode,Prism::StringNode].include?(n.value.class) ||
        (Prism::LocalVariableReadNode === n.value && n.value.name == params.requireds.first.name))
    end
    text = partial[:text].dup
    evidence = []
    methods.each do |fn|
      next unless Prism::SelfNode === fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
      read = fn.body.body.first
      next unless Prism::CallNode === read && read.name == :[] && read.arguments&.arguments&.one? &&
        Prism::SymbolNode === read.arguments.arguments.first
      key = read.arguments.arguments.first.unescaped
      cell = partial[:missing].find { _1.first == key } or next
      call = read.receiver
      next unless Prism::CallNode === call && call.name == row[:name] && !call.arguments
      make = call.receiver
      next unless Prism::CallNode === make && make.name == :new && Prism::ConstantReadNode === make.receiver &&
        make.receiver.slice == row[:owner] && make.arguments&.arguments&.one?
      next if [read,call,make].any? { _1.block || _1.safe_navigation? }
      hits = writes.select { _1.name == cell[1] }
      next unless hits.one? && Prism::LocalVariableReadNode === hits.first.value
      type = {Prism::IntegerNode=>"::Integer",Prism::StringNode=>"::String",Prism::NilNode=>"nil"}[make.arguments.arguments.first.class] or next
      next unless text.sub!(/(def self\.#{Regexp.escape(fn.name.to_s)}: .* -> )untyped$/) { $1+type }
      evidence << {method:fn.name,allocation:make.message_loc.start_offset,write:hits.first.location.start_offset,cell:,type:}
    end
    RBS::Parser.parse_signature(text)
    {text:,evidence:,entry:,partial:,requires:"standard exact class construction, no mutation or callback, fresh receiver, no global narrowing"}
  end
end
