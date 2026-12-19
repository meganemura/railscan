# frozen_string_literal: true

require File.expand_path("verification/derive/inventory")
root,out,*dirs = ARGV

def matrix(root,dir)
  Inventory.measure(root,dir).flat_map do |row|
    node = row.fetch(:node)
    arguments = node.parameters&.compact_child_nodes || []
    raise unless row.fetch(:types).size == arguments.size + 1
    (arguments + [nil]).zip(row[:types]).map do |parameter,type|
      key = [row[:path],row[:sha],node.name_loc.start_offset,parameter&.location&.start_offset]
      type = row[:member].overloads.first.method_type.block.location.source if parameter.is_a?(Prism::BlockParameterNode)
      grade = if row[:key][2] == :initialize && !parameter && type == "void"
                "void"
              elsif !Inventory.concrete?(type)
                "unknown"
              elsif type.include?("_ToS")
                "conversion"
              elsif type.include?("_Conditional")
                "class-test"
              else
                "other"
              end
      [key,{key:row[:key],line:row[:site].first,type:,grade:}]
    end
  end
end

inputs = dirs.map do |dir|
  all = matrix(root,dir)
  raise "duplicate position" unless all.size == all.to_h.size
  data = all.to_h
  p [dir,data.values.map { _1[:grade] }.tally]
  data
end
raise unless inputs.all? { _1.keys == inputs.first.keys }
records = inputs.first.keys.map do |position|
  values = inputs.map { _1.fetch(position) }
  raise if values.map { _1[:key] }.uniq.size != 1
  {position:, values:}
end
File.write(out,JSON.pretty_generate({dirs:,records:}))
inputs[0...-1].each_with_index do |source,i|
  delta = records.select { _1[:values][i][:type] != _1[:values].last[:type] }
  p [dirs[i],delta.map { |r| [r[:values].first[:key],r[:position].last,r[:values][i][:type],r[:values].last[:type]] }]
end
