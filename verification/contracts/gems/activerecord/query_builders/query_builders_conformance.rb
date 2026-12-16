# frozen_string_literal: true

# Only the tables and classes here enter these queries. No row from the
# booted app is read. Each receiver must give a relation of the same model.
require_relative "../../../conformance"

module SigfactoryQueryBuilders
end

Contracts::Conformance.run("query_builders", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_query_shelves) { |t| t.string :label }
  check.table(:sigfactory_query_books) { |t| t.integer :shelf_id }
  book = SigfactoryQueryBuilders.const_set(:Book, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_query_books"
    belongs_to :shelf, class_name: "SigfactoryQueryBuilders::Shelf"
  end)
  shelf = SigfactoryQueryBuilders.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_query_shelves"
    has_many :books, class_name: "SigfactoryQueryBuilders::Book", foreign_key: :shelf_id
  end)

  check.observing do
    row = shelf.create!(label: "Shop")
    item = book.create!(shelf_id: row.id)
    [book, book.all, row.books, shelf.find(row.id).books.load].each do |receiver|
      %i[order reorder joins left_outer_joins includes preload eager_load].each do |name|
        argument = %i[order reorder].include?(name) ? :id : :shelf
        check.holds("#{name} returns a relation of the same model") do
          result = receiver.public_send(name, argument)
          result.is_a?(ActiveRecord::Relation) && result.model == book && result.to_a == [item]
        end
      end
    end
  end
end
