# frozen_string_literal: true
require_relative "normal_inputs"

require_relative "normal_fixture"
src = <<~RBX
  def prepare
    value = if a
      first.to_s
    elsif b
      if c
        second.to_s
      else
        bounced!
      end
    end
    @result = wrap(convert(value))
  end
RBX
fn,sites = fixture(src,:prepare)
r = NormalInputs.derive(fn,sites)
raise unless r[:argument] == "::String | bool | nil" && r[:rows].size == 4
raise unless r[:calls].map(&:first) == [:convert,:wrap]
sites.each_key { |key| raise if NormalInputs.derive(fn,sites.except(key)) }
raise if NormalInputs.derive(fn,sites.transform_values { _1.merge(types:["untyped"]) })
raise if NormalInputs.derive(fn,sites.transform_values { _1.merge(complete:false) })
raise if NormalInputs.derive(*fixture(src.sub("@result","value = 7; @result"),:prepare))
raise unless NormalInputs.derive(*fixture(src.sub("if c","unless c"),:prepare))
if ARGV.first
  r = NormalInputs.derive(*fixture(File.read(ARGV.first),:required_info))
  raise unless r[:rows].size == 6 && r[:argument] == "::String | bool | nil"
  p [r[:digest],r[:argument],r[:calls],r[:rows].map { _1[:site] || _1[:implicit] }]
end

convert,wrap = r.fetch(:calls)
string = {complete:true,dependencies:["String encoding guard and binary encode return String"],outputs:["::String"]}
error = {complete:true,dependencies:["standard nil and boolean lack encoding, no rescue or custom method_missing"],raises_only:true,outputs:[]}
tables = {
  convert=>{"::String"=>string,"bool"=>error,"nil"=>error},
  wrap=>{"::String"=>string.merge(dependencies:["ordinary String#gsub and strip"])}
}
proof = NormalInputs.propagate(r,tables)
raise unless proof[:normal] == "::String" && proof[:argument] == "::String | bool | nil"
raise unless proof[:steps].first[:rules].size == 3
raise if NormalInputs.propagate(r,tables.except(wrap))[:normal]
raise if NormalInputs.propagate(r,tables.merge(convert=>tables[convert].except("bool")))[:normal]
raise if NormalInputs.propagate(r,tables.merge(convert=>tables[convert].merge("bool"=>string.merge(outputs:["::Symbol"]))))[:normal]
p proof[:steps].map { |s| [s[:site],s[:inputs],s[:result]] }
