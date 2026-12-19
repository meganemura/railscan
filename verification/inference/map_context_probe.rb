# frozen_string_literal: true
# Isolate whether a prior partial result constrains the next block check.
# Synthetic signatures model successive checker rounds, never app inputs.
require "test_helper"
Dir.mktmpdir do |dir|
  Shop.copy(dir)
  path = "app/models/context_probe.rb"
  File.write(File.join(dir,path),<<~APP)
    class ContextProbe
      def recent
        [1, 2].map { |n| payload(n) }
      end

      def explicit
        [1, 2].map { |n| "text" }
      end

      def packed
        [payload(1)]
      end
    end
  APP
  [Sigfactory::ScarpProject, Sigfactory::Project].each do |klass|
    (ENV["OBSERVE"] ? ["untyped"] : ["untyped","Array[untyped]","untyped"]).each do |hint|
      File.write(File.join(dir,"sig/context_probe.rbs"),<<~RBS)
        class ContextProbe
          def payload: (Integer) -> String
          def recent: () -> #{hint}
          def explicit: () -> #{hint}
          def packed: () -> #{hint}
        end
      RBS
      project = klass.new(dir)
      project.reading(Shop.facts.libraries&.loaded || [])
      rows = project.results([path])
      puts JSON.generate(engine:klass.name,hint:,results:rows.to_h { [_1.name,_1.body] },diagnostics:project.diagnostics([path]).size)
      $stdout.flush
    end
  end
end
