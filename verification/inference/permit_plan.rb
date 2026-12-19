# frozen_string_literal: true
require "json"
require_relative "filtered_fields"

model,controller = ARGV.map { File.read(_1) }
plan = PermitChannel.plan(model,controller) or abort "No supported syntactic path"
locate = lambda do |text,offset|
  prefix = text.byteslice(0,offset).b
  {offset:,line:prefix.count("\n")+1,column:offset-(prefix.rindex("\n") || -1)-1}
end
nodes = PermitChannel.calls(controller)
calls = plan.fetch(:obligations).map do |at,target|
  matches = nodes.select { _1.message_loc&.start_offset == at }
  raise unless matches.one?
  span = matches.first.location
  locate.call(controller,at).merge(target:,start:locate.call(controller,span.start_offset),
    stop:locate.call(controller,span.end_offset))
end
tree = Prism.parse(model).value
choices = FilteredFields.choices(model,plan.fetch(:argument))
records = tree.statements.body.first.body.body.grep(Prism::DefNode).filter_map do |fn|
  row = RecordCells.shape(model,fn.name)
  next unless row && row[:fields].values.any? { |kind,name,_| kind == :field && name == plan[:field] }
  members = row[:fields].map do |key,(kind,name,at)|
    writes = kind == :field ? PermitChannel.writes(tree,name) : []
    obligation = if name == plan[:field]
      :constructor_dispatch
    elsif choices.key?(name)
      :stable_membership
    else
      :unknown
    end
    {key:,kind:,name:,read:locate.call(model,at),writes:,obligation:,status: :open}
  end
  {method:fn.name,members:}
end
puts JSON.pretty_generate(plan.merge(read:locate.call(model,plan.fetch(:at)),calls:,records:))
