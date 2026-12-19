# frozen_string_literal: true
require_relative "batch_write_contract"

# Add conditional call evidence in a side table. Checker calls are immutable.
module BatchWriterSites
  module_function

  def derive(src,schema,table,model,boot,rows,run_boot,rbs)
    plans = BatchMulti.replay(src,rows,src,schema,table,model,boot,rows,run_boot) or return
    owner = model.fetch("name")
    ast = Prism.parse(src).value
    methods = SpineNodes.collect(ast).grep(Prism::DefNode).reject(&:receiver)
    sites = BatchMulti.sites(src)
    plans.filter_map do |plan|
      contract = BatchWriteContract.compare(src,rows,rbs,owner,plan) or next
      site = sites.find { _1[:assignment].lefts.first.location.start_offset == plan[:slots].first[:offset] }
      next unless site
      fields = model.fetch("attributes") + model.fetch("virtual_attributes")
      writes = contract[:slots].zip(site[:assignment].lefts).map do |slot,node|
        name = node.name.to_s
        line = node.message_loc.start_line
        matches = rows.select { _1[:line] == line && _1[:name].to_s == name }
        next unless matches.one? && matches.first[:kind].to_s == "unknown" && matches.first[:reached] == []
        next unless slot[:relation] == :compatible && !methods.any? { _1.name == node.name }
        columns = fields.select { _1["name"] == name.delete_suffix("=") }
        next unless columns.one?
        column = columns.first
        next unless column["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
        next unless [false,true].include?(column["null"])
        type = column["writes"]
        next unless type && type.match?(/\A::(?:Integer|String)\??\z/)
        type += "?" if column["null"] && !type.end_with?("?")
        next unless type == slot.dig(:declaration,:domain)
        {line:,offset:node.message_loc.start_offset,target:"::#{owner}##{name}",operand:slot[:operand],
         attribute:column.dup.freeze,verified:false}
      end
      {contract:,writes:,requires:"standard AR attribute writer, same boot RBS, no external overrides or decorators, no STI subtype dispatch"}
    end
  end

  module SpineNodes
    def self.collect(ast)
      nodes = [ast]
      nodes.each { |n| nodes.concat(n.compact_child_nodes) }
      nodes
    end
  end
end
