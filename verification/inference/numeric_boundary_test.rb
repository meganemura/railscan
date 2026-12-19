require_relative "numeric_boundary"
require_relative "normal_arithmetic_case"
source = ArithmeticCase::SOURCE
env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
entries = %w[::Integer ::String ::NilClass].to_h { [_1,{type:_1,boot:"fixture",id:_1,standard:true,exact:true}] }
run = ->(hits,closed=true) { NumericBoundary.derive(source,"fixture",env,hits,entries.keys,closed:) }
proof = run.call(entries) or raise
raise unless proof[:field] == :@page && proof[:contract] == "::_ToI"
raise if run.call(entries,false) || run.call(entries.except("::String"))
raise if run.call(entries.transform_values { _1.merge(standard:false) })
Object.class_eval(source)
odd = Object.new
def odd.to_i = 2.5
raise unless Window.new(odd).start == 30.0
raise if run.call(entries.merge("::String"=>entries["::String"].merge(type:"::Object")))
