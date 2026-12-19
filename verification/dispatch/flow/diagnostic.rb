# Negative control only. Never install these speculative signatures.
require_relative "cases"
require "tmpdir"

Dir.mktmpdir do |dir|
  Dir.chdir(dir) do
    Dir.mkdir("sig")
    File.write("chain.rb", Cases::CASES[:narrow])
    File.write("Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
    ["untyped", "false"].each do |flag|
      File.write("sig/chain.rbs", <<~RBS)
        class Chain
          def start: (untyped) -> untyped
          private def visit: (Integer) -> untyped
          private def carry: (Integer | String, #{flag}) -> untyped
        end
      RBS
      system("scarp", "check", "--calls", "--format=json", "--output=#{flag}.json")
      raise unless [0, 1].include?($?.exitstatus)
      rows = JSON.parse(File.read("#{flag}.json")).fetch("files")
      issues = rows.flat_map { _1.fetch("diagnostics", []) }
      raise issues.inspect unless issues.one? && issues.first.fetch("code") == "Ruby::ArgumentTypeMismatch" &&
        issues.first.fetch("start") == {"line" => 6, "column" => 10}
      puts [flag, issues.first.fetch("header")].inspect
    end
  end
end
