# frozen_string_literal: true
# Keep each tuple alternative intact until after the block transfer.
module TupleInputs
  module_function
  def atoms(t)
    case t
    when RBS::Types::Union then t.types.flat_map { atoms(_1) }
    when RBS::Types::Optional then atoms(t.type) + ["nil"]
    else [t.to_s]
    end
  end

  def extract(reports,path,expr)
    texts = reports.map do |report|
      hits = map_hits(report,path,expr)
      return unless hits.size == 1 && hits.first.drop(1) == ["typed",["::Array#map"]]
      i = report["calls"].index(hits.first)
      report["expressions"].fetch(i)[2]
    end
    return unless texts.uniq.size == 1 && texts.first && Inventory.concrete?(texts.first)
    t = RBS::Parser.parse_type(texts.first)
    options = RBS::Types::Union === t ? t.types : [t]
    rows = options.map do |array|
      return unless RBS::Types::ClassInstance === array && array.name.to_s == "::Array" && array.args.size == 1
      tuple = array.args.first
      return unless RBS::Types::Tuple === tuple && tuple.types.size >= 2
      tuple.types.map { atoms(_1).uniq }
    end
    {texts:,rows:}
  rescue RBS::ParsingError
    nil
  end
end
