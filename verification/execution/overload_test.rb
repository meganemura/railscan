require "tmpdir"
require "open3"
require "rbs"
require_relative "../../lib/sigfactory/overloads"
loader=RBS::EnvironmentLoader.new
loader.add(library:"bigdecimal")
env=RBS::Environment.from_loader(loader).resolve_type_names
method=RBS::DefinitionBuilder.new(env:env).build_instance(RBS::TypeName.parse("::Integer")).methods.fetch(:+)
m=Sigfactory::Overloads
arms=method.method_types.map do |t|
  f=t.type
  raise unless f.required_positionals.size==1 && f.rest_positionals.nil? && t.block.nil?
  m::Overload.new(1,0,false,[],[],false,nil,f.return_type.to_s,false)
end
shape=m::Call.new(1,false,[],false,false)
raise unless arms.first.returns=="::BigDecimal" && m.agree?(arms.take(1),shape) && !m.agree?(arms,shape)
puts arms.map(&:returns).join(",")
Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/sig")
  File.write("#{dir}/Steepfile", <<~SRC)
    target :lib do
      library "bigdecimal"
      signature "sig"
      check "probe.rb"
    end
  SRC
  File.write("#{dir}/sig/test.rbs", <<~SRC)
    class Sample
      def loose: (untyped) -> nil
      def fixed: (Integer) -> nil
    end
  SRC
  File.write("#{dir}/probe.rb", <<~SRC)
    class Sample
      def loose(x)
        2 + x
      end
      def fixed(x)
        2 + x
      end
    end
  SRC
  out,status=Open3.capture2e("steep","check","-j","1",chdir:dir)
  raise out unless status.exitstatus==1 && out.scan(/body have type `([^`]+)`/).flatten==%w[::BigDecimal ::Integer]
  require "#{dir}/probe"
  raise unless [Sample.new.loose(7),Sample.new.fixed(7)] == [9,9]
  puts "Two intended diagnostics, two integer runtime results"
end
