# frozen_string_literal: true
# Execute from a checkout under test with bundle exec ruby -Itest.
require "test_helper"
require_relative "dead_choice"
Sigfactory::Project.prepend(DeadChoice)
ENV["SIGFACTORY_LAST_STATEMENT"] = "1"
examples = {
  literal: 'n = Integer("1", exception: item); "done"',
  independent: 'n = Integer("1", exception: item); out = "done"; out',
  alias_dead: 'n = Integer("1", exception: item); other = n; "done"',
  alias_live: 'n = Integer("1", exception: item); other = n; other',
  repeated: 'n = Integer("1", exception: item); n = "done"; n',
  early: 'n = Integer("1", exception: item); return n if item; "done"',
  nested: 'n = (other = Integer("1", exception: item)); other',
  captured: 'n = Integer("1", exception: item); [1].each { |v| n = v }; n'
}
Dir.mktmpdir do |dir|
  Shop.copy(dir)
  path = "app/models/probe_choice.rb"
  File.write(File.join(dir,path), "class ProbeChoice\n"+examples.map { |k,v| "def #{k}(item); #{v}; end" }.join("\n")+"\nend\n")
  File.write(File.join(dir,"sig/probe_choice.rbs"),"class ProbeChoice\n"+examples.keys.map { "def #{_1}: (untyped item) -> untyped" }.join("\n")+"\nend\n")
  arms = %w[0 1 0].map do |flag|
    Thread.current[:dead_choice] = []
    ENV["SLICE_PROBE"] = flag
    project = Sigfactory::Project.new(dir)
    project.reading(Shop.facts.libraries&.loaded || [])
    results = project.results([path]).to_h { [_1.name,_1.body] }
    puts JSON.generate(flag: flag, results: results, slices: Thread.current[:dead_choice])
    results
  end
  raise unless arms.first == arms.last && arms.first.size == examples.size
  delta = arms[1].reject { |k,v| arms.first[k] == v }
  raise delta.inspect unless delta == %w[literal independent alias_dead].to_h { [_1,"::String"] }
end
