require "tmpdir"
require_relative "tail_contract"

Dir.mktmpdir do |dir|
  File.write("#{dir}/test.rbs", <<~RBS)
    class Record
      def errors: () -> Bag
    end
    class Bag
      def add: (String) -> Object
      def item: () -> Object?
    end
    class ChildBag < Bag
      def add: (Integer) -> String
             | ...
    end
    class OptionalRecord
      def errors: () -> Bag?
    end
  RBS
  loader = RBS::EnvironmentLoader.new
  loader.add(path: Pathname(dir))
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
  check = lambda do |src, owners = ["::Record"], receivers = ["::Bag"]|
    tree = Prism.parse("def f; return false if skip; #{src}; end")
    raise unless tree.success?
    TailContract.check(builder,tree.value.statements.body.first,owners,receivers)
  end
  src = "errors.add(unknown + value)"
  raise unless check.call(src)[:normal] == %w[false ::Object]
  raise if check.call(src,["::OptionalRecord"])
  raise if check.call(src,["::Record"],%w[::Bag ::ChildBag])
  raise unless check.call("errors&.add(x)")[:normal] == %w[false ::Object]
  optional = check.call("errors&.item", ["::OptionalRecord"])
  raise unless optional[:normal] == %w[false ::Object nil] && optional[:nil_paths] == %i[skipped returned]
  raise unless check.call("errors&.add(x)",["::OptionalRecord"])[:nil_paths] == [:skipped]
  raise unless check.call("errors.item")[:nil_paths] == [:returned]
  raise if check.call("errors.add(x) { break }")
  raise if check.call("return x if ok; errors.add(x)")
  puts "tail contract OK"
end

if ARGV.any?
  path, owner, method, *receivers = ARGV
  tree = Prism.parse_file(path)
  raise unless tree.success?
  klass = tree.value.statements.body.grep(Prism::ClassNode).find { "::" + _1.constant_path.slice == owner }
  fn = klass.body.body.grep(Prism::DefNode).find { !_1.receiver && _1.name.to_s == method }
  loader = RBS::EnvironmentLoader.new
  loader.add(path:Pathname(ENV.fetch("PROBE_RBS")))
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
  puts JSON.generate(probe_only:TailContract.check(builder,fn,[owner],receivers))
end
