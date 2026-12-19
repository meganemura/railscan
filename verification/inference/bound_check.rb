# frozen_string_literal: true
require_relative "delivery_state"
out = ARGV.fetch(0)
root = "#{out}/overlay"
flow = DeliveryState.new(root,controllers:true)
%w[scarp steep].each do |checker|
  paths = %w[before bound].map do |stage|
    Dir["#{out}/#{checker}-#{stage}/*/report.json"].max_by { File.basename(File.dirname(_1)).to_i }
  end
  control,after = paths.map { JSON.parse(File.read(_1)) }
  raise unless control["notes"] == after["notes"] && after["state"] == after["updated"]
  raise unless after["summary"]["typed"] == control["summary"]["typed"] + 4
  sig = File.join(File.dirname(paths.last),"sig")
  index = Inventory.index(sig)
  %i[fill fill_optional].each do |id|
    key = ["::Annotation","write_bound",id.to_s]
    value = after["state"].to_h.fetch(key)
    method = index.fetch(["::Annotation",:instance,id]).first.last.overloads.first.method_type
    param = method.type.required_positionals.first.type
    raise unless method.type.return_type == param
    if id == :fill
      raise unless method.type_params.first.upper_bound.to_s == value.first && param.to_s == "Input"
    else
      raise unless method.type_params.first.upper_bound.to_s == "::Object"
      raise unless RBS::Types::Optional === param && RBS::Types::Intersection === param.type
      raise unless param.type.types.map(&:to_s) == ["Input",value.first]
    end
  end
  variant = "#{out}/#{checker}-intersection-variant"
  if File.directory?(variant)
    %w[annotation.rbs write_bounds.rbs].each { |f| raise unless FileUtils.compare_file("#{variant}/#{f}","#{sig}/#{f}") }
  end
  Dir["#{out}/#{checker}-bound/*/report.json"].each do |path|
    data = JSON.parse(File.read(path))
    existing = data["updated"].filter_map { |(owner,kind,id),v| [[owner,:return,id.to_sym],v] if kind == "return" }.to_h
    claims,proof = WriteBound.solve(flow.rows,existing)
    witness = data["evidence"].find { _1["group"] == "write_bound" }
    raise unless witness.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,proof]))
  end
end
