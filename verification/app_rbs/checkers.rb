# frozen_string_literal: true
require "sigfactory"
require "scarp"
require "sigfactory/scarp_project"
require "steep"
require "tmpdir"

raw = File.read(ARGV.fetch(0))
generic = "(untyped name, *untyped traits_and_overrides) ?{ (untyped) -> untyped } -> untyped"
definitions = raw[/  def create: .*?(?=\n  def create_list:)/m] or raise
plain = "(:domain, **untyped) -> ::Domain"
trait = "(:domain, :github_with_selector, **untyped) -> ::Domain"
limited = "  def create: #{plain}\n    | #{trait}\n    | #{generic}"
File.write(ARGV.fetch(1),limited)
closed = "  def create: (:domain, :github_with_selector) -> ::Domain\n    | #{generic}"
[definitions,limited,closed].each_with_index do |body,round|
  Dir.mktmpdir do |dir|
    File.write("#{dir}/Steepfile", "target :app do\n disable_collection\n signature 'source.rbs'\n check 'sample.rb'\nend\n")
    File.write("#{dir}/source.rbs", <<~RBS)
      class Domain
        def id: () -> Integer
        def id=: (Integer?) -> Integer?
      end
      class Runner
        def run: (String) -> untyped
        def consume: (untyped) -> untyped
      #{body}
      end
    RBS
    File.write("#{dir}/sample.rb", <<~RB)
      class Runner
        def run(s)
          consume(create(:domain, domain: "foo.github.io"))
          consume(create(:domain, :github_with_selector))
          consume(create(:domain, :github_with_selector) { |d| d.id = nil })
          consume(create(:domain, :custom))
          consume(create(:domain, :github_with_selector, selector: s))
        end
      end
    RB
    [Sigfactory::Project,Sigfactory::ScarpProject].each do |backend|
      calls = backend.new(dir).calls(["sample.rb"]).select { _1.name == "consume" }
      values = calls.map { _1.arguments.first.last }
      p [round,backend,values]
      raise unless values == [["::Domain"]*5,%w[::Domain ::Domain untyped untyped ::Domain],
        %w[untyped ::Domain untyped untyped untyped]].fetch(round)
    end
  end
end
