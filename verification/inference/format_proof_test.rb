require "tmpdir"
require_relative "format_proof"

source = "def index; respond_to { |f| f.html { render plain: value } }; end"
arms = FormatExits.exits(Prism.parse(source).value.statements.body.first)
Dir.mktmpdir do |dir|
  File.write("#{dir}/probe.rbs", <<~RBS)
    class RootView
      def render: (*untyped) -> String
    end
    class ChildView < RootView
      def render: (Integer) -> String
                | ...
    end
    class MixedView < RootView
      def render: (Integer) -> Integer
                | ...
    end
    class UnknownView < RootView
      def render: (Integer) -> untyped
                | ...
    end
  RBS
  loader = RBS::EnvironmentLoader.new
  loader.add(path: Pathname(dir))
  env = RBS::Environment.from_loader(loader).resolve_type_names
  builder = RBS::DefinitionBuilder.new(env:env)
  [["ChildView",:conditional],["MixedView",:hold],["UnknownView",:hold],["MissingView",:unread]].each do |name,expected|
    row = FormatProof.check(builder,["::"+name],arms)
    p [name,row[:status],row[:rows]&.flatten&.map { _1[:result] }]
    raise unless row[:status] == expected
  end
  raise unless FormatProof.check(builder,%w[::ChildView ::MixedView],arms)[:status] == :hold
end
