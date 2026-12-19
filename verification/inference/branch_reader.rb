# frozen_string_literal: true
require_relative "branch_ledger"

module BranchReader
  module_function

  def derive(klass,path,row,index,boot)
    return unless boot == row[:boot] && path == row[:path] && row[:owner] == "::#{klass.name}"
    source = File.read(path)
    return unless Digest::SHA256.hexdigest(source) == row[:digest]
    parsed = Prism.parse(source)
    return unless parsed.success? && parsed.value.statements.body.one?
    host = parsed.value.statements.body.first
    return unless Prism::ClassNode === host && host.constant_path.slice == klass.name
    name = row[:field].to_s.delete_prefix("@").to_sym
    nodes = [host]
    nodes.each do |node|
      return if Prism::CallNode === node && %i[attr_writer attr_accessor instance_variable_set
        remove_instance_variable define_method class_eval module_eval alias_method].include?(node.name)
      nodes.concat(node.compact_child_nodes)
    end
    writes = nodes.select { _1.type.to_s.start_with?("instance_variable_") &&
      _1.type != :instance_variable_read_node && _1.name == row[:field] }
    return unless writes.map { _1.location.start_offset }.sort == index[:writes]
    entries = host.body.body.grep(Prism::CallNode).select do |call|
      call.name == :attr_reader && !call.receiver && !call.block && call.arguments&.arguments&.any? do |key|
        Prism::SymbolNode === key && key.unescaped == name.to_s
      end
    end
    writer = host.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name == row[:name] }
    return unless entries.one? && writer.one? && Digest::SHA256.hexdigest(writer.first.slice) == row[:source]
    return unless klass.method(:attr_reader).owner == Module
    [entries.first,writer.first].zip([name,row[:name]]).each do |node,method|
      loaded = klass.instance_method(method)
      return unless loaded.owner == klass && loaded.source_location&.take(2) == [path,node.location.start_line]
    end
    stored = BranchWriter.storage(row,index) or return
    {name:,signature:"() -> #{stored[:type]}",stored:,at:entries.first.location.start_offset,
      premise:"standard attr_reader, unchanged loaded file, exact receiver and no injected definitions",status: :conditional}
  rescue NameError
    nil
  end
end
