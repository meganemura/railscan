require_relative "relation_context"
require "tmpdir"
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p("#{dir}/app/models")
  File.write("#{dir}/probe.rbs", <<~RBS)
    module Policy::ClassMethods
      def visible: (?actor: untyped) -> untyped
      def related: (?actor: untyped) -> untyped
    end
    module Policy
    end
    class Note
      extend Policy::ClassMethods
      def self.shared: () -> Note::ActiveRecord_Relation
      class ActiveRecord_Relation
      end
    end
  RBS
  loader = RBS::EnvironmentLoader.new
  loader.add(path:Pathname(dir))
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
  definition = builder.build_singleton(RBS::TypeName.parse("::Note"))
  check = lambda do |expr|
    File.write("#{dir}/app/models/policy.rb", <<~RUBY)
      module Policy
        class_methods do
          def visible(actor: Current.actor)
            if actor
              related
            else
              shared
            end
          end
          def related(actor: Current.actor)
            #{expr}
          end
        end
      end
    RUBY
    RelationContext.infer(definition,:visible,"::Note::ActiveRecord_Relation",RelationContext.index(dir))
  end
  raise unless check.call("actor.notes.or(shared).distinct")[:requirements].first[:association] == :notes
  raise if check.call("actor.notes.or(shared).to_a")
  raise if check.call("actor.notes.or(visible).distinct")
  raise if check.call("actor.notes.or(shared(actor)).distinct")
  puts "default relation context OK"
end
