# frozen_string_literal: true
require_relative "batch_yield"

module BatchPredicates
  module_function

  # A conditional method summary on objects after the linked writes.
  # It does not cover every possible instance or user-defined equality.
  def after_writes(model,proof)
    return unless proof[:hashes][1] == Digest::SHA256.hexdigest(model)
    tree = Prism.parse(model)
    return unless tree.success?
    classes = tree.value.statements.body.grep(Prism::ClassNode).select { "::#{_1.name}" == proof[:element] }
    return unless classes.one?
    methods = classes.first.body.body.grep(Prism::DefNode).reject(&:receiver)
    methods.filter_map do |fn|
      next unless !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
      next unless methods.count { _1.name == fn.name } == 1
      op = fn.body.body.first
      next unless CountRegion.ordinary?(op) && op.name == :== && op.arguments&.arguments&.one?
      next unless Prism::IntegerNode === op.arguments.arguments.first
      read = op.receiver
      next unless CountRegion.ordinary?(read) && !read.receiver && !read.arguments
      next if methods.any? { |m| [read.name,:"#{read.name}="].include?(m.name) }
      writers = proof[:writes].select { _1[:writer] == :"#{read.name}=" }
      next unless writers.one? && writers.first[:same] && writers.first[:domain] == "::Integer?"
      {owner:proof[:element],method:fn.name,line:fn.location.start_line,rbs:"def #{fn.name}: () -> bool",
       writer:writers.first,model:proof[:hashes][1],sites:[read.location.start_offset,op.message_loc.start_offset],
       verified:false,requires:proof[:requires]+["same object after writes, no further writes, exact Integer and nil equality on integer literals"]}
    end
  end
end
