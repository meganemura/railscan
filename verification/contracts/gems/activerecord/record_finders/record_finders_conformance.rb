# frozen_string_literal: true

# Runs first, last, take and their forms ending in ! on the bundle's own Active Record, on tables
# of its own in memory: on a relation, a loaded relation, a has_many
# collection, a loaded collection, and the model's class, each gives one
# record of the model or nil without a count, and an Array of the model's
# records with one, an empty Array on no rows. It also checks that each
# of these answers with the def of the locked files: the relation with
# FinderMethods, the collection with FinderMethods for first and with
# CollectionProxy for last and take, the class with the delegate line of
# Querying. It runs in the bundle that the conformances share, whose
# application gives Active Record.

require_relative "../../../conformance"

# The collection finds its class by name.
module SigfactoryRecordFinders; end

Contracts::Conformance.run("record_finders", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_finder_shelves) { |t| t.string :label }
  check.table(:sigfactory_found_records) do |t|
    t.integer :shelf_id
    t.string :label
  end
  record = SigfactoryRecordFinders.const_set(:Record, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_found_records" })
  shelf = SigfactoryRecordFinders.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_finder_shelves"
    has_many :records, class_name: "SigfactoryRecordFinders::Record", foreign_key: :shelf_id, inverse_of: :shelf
  end)

  record.belongs_to :shelf, class_name: "SigfactoryRecordFinders::Shelf", inverse_of: :records

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  finders = File.join(root, "lib/active_record/relation/finder_methods.rb")
  proxy = File.join(root, "lib/active_record/associations/collection_proxy.rb")
  answered = { first: [ActiveRecord::FinderMethods, finders], last: [ActiveRecord::Associations::CollectionProxy, proxy],
               take: [ActiveRecord::Associations::CollectionProxy, proxy] }
  %i[first! last! take!].each { |name| answered[name] = [ActiveRecord::FinderMethods, finders] }
  answered.each do |name, (owner, file)|
    check.holds("a relation answers #{name} with FinderMethods of the locked file") do
      method = record.all.class.instance_method(name)
      method.owner == ActiveRecord::FinderMethods && method.source_location&.first == finders
    end
    check.holds("a collection answers #{name} with #{owner} of the locked file") do
      method = shelf.new.records.class.instance_method(name)
      method.owner == owner && method.source_location&.first == file
    end
    check.holds("a model's class answers #{name} with the delegate line of Querying") do
      method = record.singleton_class.instance_method(name)
      method.owner == ActiveRecord::Querying && method.source_location&.first == File.join(root, "lib/active_record/querying.rb")
    end
  end

  # Without a count each finder gives a record of the model, or nil on
  # no rows; with one it gives an Array of the model's records, empty on
  # no rows, never a relation.
  found = lambda do |rows, none, model|
    %i[first last take].all? do |name|
      one = rows.public_send(name)
      many = rows.public_send(name, 2)
      nothing = none.public_send(name)
      empty = none.public_send(name, 2)
      one.instance_of?(model) && nothing.nil? && many.instance_of?(Array) && many.size == 2 && many.all? { _1.instance_of?(model) } &&
        empty.instance_of?(Array) && empty.empty?
    end
  end

  required = lambda do |rows|
    %i[first! last! take!].all? { |name| rows.public_send(name).instance_of?(record) }
  end
  absent = lambda do |rows|
    %i[first! last! take!].all? do |name|
      rows.public_send(name)
      false
    rescue ActiveRecord::RecordNotFound
      true
    end
  end

  check.observing do
    stocked = shelf.create!(label: "stocked")
    bare = shelf.create!(label: "bare")
    3.times { |index| record.create!(shelf_id: stocked.id, label: "row #{index}") }
    relation = record.where(shelf_id: stocked.id)
    missing = record.where(label: "missing")
    id = relation.first.id
    [record, relation].each do |rows|
      check.holds("a repeated id gives one record unless the caller passed an array") do
        rows.find(id, id).instance_of?(record) && rows.find([id, id]) == [rows.find(id)]
      end
    end
    [record, relation, stocked.records.load].each do |rows|
      check.holds("a single key finds a record and a block can miss") do
        rows.find(id).instance_of?(record) && rows.find { _1.id == id }.instance_of?(record) && rows.find { false }.nil?
      end
    end
    [record, relation, stocked.records].each do |rows|
      check.holds("a column finds its record and a missing value gives nil or raises") do
        next false unless rows.find_by(label: "row 1").instance_of?(record) && rows.find_by(label: "missing").nil?
        next false unless rows.find_by!(label: "row 1").instance_of?(record)
        begin
          rows.find_by!(label: "missing")
          false
        rescue ActiveRecord::RecordNotFound
          true
        end
      end
      check.holds("an unknown column cannot find a row") do
        begin
          rows.find_by(no_such_column: "row 1")
          false
        rescue ActiveRecord::StatementInvalid
          true
        end
      end
      check.holds("a matching and a missing value give true and false") do
        rows.exists?(label: "row 1").equal?(true) && rows.exists?(label: "missing").equal?(false)
      end
    end
    check.holds("a finder ending in ! gives one record or raises on a relation and a collection") do
      required.(relation) && absent.(missing) && required.(relation.load) && absent.(missing.load) &&
        required.(stocked.records) && absent.(bare.records) && required.(stocked.records.load) && absent.(bare.records.load)
    end
    check.holds("a relation gives a record or nil, and an Array with a count") { found.(relation, missing, record) }
    check.holds("a loaded relation gives a record or nil, and an Array with a count") { found.(relation.load, missing.load, record) }
    check.holds("a relation with a limit gives a record or nil, and an Array with a count") { found.(relation.limit(3), missing.limit(3), record) }
    check.holds("a collection gives a record or nil, and an Array with a count") { found.(stocked.records, bare.records, record) }
    check.holds("a loaded collection gives a record or nil, and an Array with a count") do
      found.(shelf.find(stocked.id).records.tap(&:load), shelf.find(bare.id).records.tap(&:load), record)
    end
    check.holds("a model's class gives a record or nil, and an Array with a count") do
      with_rows = %i[first last take].map { |name| [record.public_send(name), record.public_send(name, 2)] }
      present = required.(record)
      record.delete_all
      without = %i[first last take].map { |name| [record.public_send(name), record.public_send(name, 2)] }
      present && absent.(record) && with_rows.all? { |one, many| one.instance_of?(record) && many.instance_of?(Array) && many.size == 2 && many.all? { _1.instance_of?(record) } } &&
        without.all? { |one, many| one.nil? && many == [] }
    end
  end
end
