# frozen_string_literal: true

require_relative "formal_project"

Dir.mktmpdir do |root|
  FileUtils.mkdir_p(%w[lib sig/own_results].map { File.join(root, _1) })
  File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'lib'\n signature 'sig'\nend\n")
  own = "#{root}/sig/own_results/results.rbs"
  initial = <<~RBS
    class ::Cart
      def order: (untyped) -> untyped
      def external: () -> untyped
      private def pack: (untyped item) -> untyped
      private def display_item: (untyped item) -> untyped
    end
  RBS
  methods = %w[pack display_item].map do |name|
    Sigfactory::Parameters::Method.new(owner: "::Cart", name:, callers: ["::Cart"], open: nil,
      parameters: [Sigfactory::Facts::Parameter.new(kind: "req", name: "item")])
  end
  project = -> { Sigfactory::Project.open(root) }
  [["'tea'", ""], ["other", ""], ["(other ? 'tea' : other)", ""],
   ["'tea'", "item = external"], ["'tea'", "item = external if item"]].each do |actual, prelude|
    File.write(own, initial)
    File.write("#{root}/lib/cart.rb", <<~SRC)
      class Cart
        def order(other)
          pack(#{actual})
        end
        private
        def pack(item)
          #{prelude}
          display_item((item ? item : 'tea').size)
        end
        def display_item(item) = item.to_s
      end
    SRC
    result = CombinedParameters.settle(root, methods, project.call, &project)
    types = -> { File.read(own).scan(/private def \w+: \((\S+) item/).flatten }
    baseline = types.call
    if ENV["SIGFACTORY_CHECKER"] == "steep"
      puts [actual, prelude, result[:rounds], baseline].inspect
      next
    end
    File.write(own, initial)
    snapshot = SourceSnapshot.new(root, ["Steepfile"])
    settled = CombinedParameters.decide(project.call, methods, root)
    slots = settled.select { _1.type == "::String" }.map { [_1.owner, _1.method, _1.parameter] }
    make = lambda do
      FormalProject.new(root, slots, snapshot)
    end
    candidate = CombinedParameters.settle(root, methods, project.call, &make)
    expected = actual == "'tea'" ? ["::String", prelude.empty? ? "::Integer" : "untyped"] : %w[untyped untyped]
    raise [expected, types.call].inspect unless types.call == expected
    puts [actual, prelude, result[:rounds], baseline, candidate[:rounds], types.call].inspect
  end
end

require "scarp"
Dir.mktmpdir do |root|
  File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'app.rb'\n signature 'app.rbs'\nend\n")
  source = +""
  sig = +""
  %w[Cart Guest].each do |name|
    source << <<~SRC
      class #{name}
        def order(other) = pack(#{name == "Cart" ? "'tea'" : "other"})
        private
        def pack(item)
          display_item((item ? item : 'tea').size)
        end
        def display_item(item) = item
      end
    SRC
    sig << <<~RBS
      class ::#{name}
        def order: (untyped) -> untyped
        private def pack: (#{name == "Cart" ? "::String" : "untyped"} item) -> untyped
        private def display_item: (untyped item) -> untyped
      end
    RBS
  end
  File.write("#{root}/app.rb", source)
  File.write("#{root}/app.rbs", sig)
  scope = Module.new
  scope.module_eval(source)
  external = Object.new
  def external.size = :outside
  raise unless scope::Guest.new.order(external) == :outside
  snapshot = SourceSnapshot.new(root, ["Steepfile"])
  project = FormalProject.new(root, [["::Cart", "pack", "item"]], snapshot)
  calls = project.calls.select { _1.name == "display_item" }
  actual = calls.map { [_1.reached, _1.arguments.first.last] }
  raise actual.inspect unless actual == [[["::Cart#display_item"], "::Integer"], [["::Guest#display_item"], "untyped"]]
  puts actual.inspect
  File.write("#{root}/app.rb", source + "class Cart; end\n")
  reopened = FormalProject.new(root, [["::Cart", "pack", "item"]], SourceSnapshot.new(root, ["Steepfile"]))
  calls = reopened.calls.select { _1.name == "display_item" }
  raise unless calls.size == 2 && calls.all? { _1.arguments.first.last == "untyped" }
  File.write("#{root}/app.rb", source)
  File.write("#{root}/outside.rb", "class Cart; def pack(item) = item; end")
  begin
    project.calls
    raise "missed unchecked file"
  rescue RuntimeError => error
    raise unless error.message == "source mismatch"
  end

  File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check '.'\n signature 'app.rbs'\nend\n")
  check = lambda do |other|
    File.write("#{root}/outside.rb", other)
    snapshot = SourceSnapshot.new(root, ["Steepfile"])
    staged = FormalProject.new(root, [["::Cart", "pack", "item"]], snapshot)
    staged.calls.select { _1.name == "display_item" }.map { _1.arguments.first.last }
  end
  raise unless check.call("class Box; end") == %w[::Integer untyped]
  raise unless check.call("class Cart; end") == %w[untyped untyped]
  raise unless check.call("class Box; end") == %w[::Integer untyped]
  begin
    check.call("class Box; include X; end")
    raise "ignored include"
  rescue RuntimeError => error
    raise unless error.message == "unknown class effect"
  end
end
