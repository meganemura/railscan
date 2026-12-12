# frozen_string_literal: true

require "test_helper"

# Plain Steep on a module the app mixes into a library class, as an
# initializer does with `ActiveSupport.on_load(:active_record) { include M }`:
# its methods run on that class, so a call in one is checked on it.
class PatchedModuleTest < Minitest::Test
  PATCH = Railscan::Facts::Patch.new(name: "ActiveRecord::Base", includes: ["Archivable"], extends: ["Archivable::ClassMethods"])

  def test_the_methods_of_a_module_mixed_into_a_library_class_run_on_it
    # Reflect names the module class_methods makes, which the source alone
    # does not declare.
    class_methods = Railscan::Facts::Namespace.new(
      name: "Archivable::ClassMethods", kind: "module", superclass: nil, includes: [], extends: [], self_type: nil,
      constants: [], record: nil, url_helpers: nil, generated_methods: [], mailer_actions: [],
      defined_methods: [
        Railscan::Facts::Method.new(name: "archived_by", singleton: false, visibility: "public", parameters: [Railscan::Facts::Parameter.new(kind: "req", name: "name")])
      ]
    )
    facts = Shop.facts.with(patches: [*Shop.facts.patches, PATCH], namespaces: [*Shop.facts.namespaces, class_methods].sort_by(&:name))
    ruby = <<~RUBY
      module Archivable
        extend ActiveSupport::Concern

        class_methods do
          def archived_by(name)
            has_many(name)
            has_mny(name)
          end
        end

        def archive_note
          archive_label
        end

        private

        def archive_label = "archived"
      end
    RUBY
    assert_equal ["app/probe.rb:7:6: [error] Type `singleton(::ActiveRecord::Base)` does not have method `has_mny`"],
                 Probe.check(ruby, facts: facts, outlined: true).map(&:to_s)
  end
end
