# railscan

railscan reads the models of a booted Rails app and writes RBS that names every column and every association.
With those signatures, plain Steep refuses a misspelled column, a misspelled association, a value of the wrong type, and the id of another table.
`railscan check` runs Steep and says each of those refusals in the model's own words.

## Quick start

railscan is not on RubyGems yet. Point the app's Gemfile at a checkout:

```ruby
group :development do
  gem "railscan", path: "../railscan", require: false
end
```

The signatures build on the Rails signatures of [gem_rbs_collection](https://github.com/ruby/gem_rbs_collection), so install those once with `bundle exec rbs collection init` and `bundle exec rbs collection install`. Then give Steep a target that reads `sig/railscan`:

```ruby
# Steepfile
target :app do
  signature "sig"
  check "app"
end
```

Write the signatures. railscan boots the app in a child process, reads its models, and writes one file per model:

```
$ bundle exec railscan rbs
wrote sig/railscan/application_record.rbs
wrote sig/railscan/comment.rbs
wrote sig/railscan/coupon.rbs
wrote sig/railscan/customer.rbs
wrote sig/railscan/gift_coupon.rbs
wrote sig/railscan/line_item.rbs
wrote sig/railscan/order.rbs
```

Check the app. A misspelled column in a query is an error, with the name the model does have:

```ruby
Order.where(customer: @customer, staus: %w[paid shipped])
```

```
$ bundle exec railscan check
app/services/checkout.rb:17:37: [error] Order has no column staus. Did you mean status? (columns: id, customer_id, coupon_id, status, total, placed_at, note, created_at, updated_at)
1 diagnostic
```

The example app is in `test/fixture/shop`.

## Commands

Run each command from the app's root.

- `railscan facts [--json]` boots the app, reads its models, and writes `.railscan/facts.json`. With `--json` it also prints them. When the app does not boot, it prints the app's own error and one line that says so, and exits 1.
- `railscan rbs` writes `sig/railscan/` from the facts. It reads the app again only when an input changed since the facts were written: `db/schema.rb` or `db/structure.sql`, `app/models/**/*.rb`, `config/railscan.rb`, or `Gemfile.lock`. railscan owns `sig/railscan/`: it removes a file that no model gives any more, and a second run writes nothing.
- `railscan check [--json] [--frozen] [PATH ...]` brings the facts and the signatures up to date, then type checks the app with its Steepfile, in process. It prints each error and warning as `path:line:column: [severity] message`, then the count on stderr. It exits 0 when there is none and 1 otherwise. A path limits the check to those files.
  - `--json` prints one object per diagnostic: `path`, `line`, `column`, `severity`, `id`, and `message`, and for a rewritten one also `model`, `kind` (`missing_column`, `missing_association`, or `wrong_type`), `name`, and `suggestion`.
  - `--frozen` is for CI. It never boots the app: it reads the committed `.railscan/facts.json` and `sig/railscan/`, and exits 2 with the name of the file when either is stale. Commit both.
- `railscan untyped [--json]` lists what railscan leaves untyped, why, and what the app can do about it.

## What railscan rewrites

`railscan check` rewrites a diagnostic when Steep refused a call to one of the query methods (`where`, `find_by`, `order`, `pluck`, `includes`, `update!`, `create!`, and the others in `lib/railscan/registry.rb`) and the facts explain why:

```
app/services/checkout.rb:17:37: [error] Order has no column staus. Did you mean status? (columns: ...)
app/services/checkout.rb:22:38: [error] LineItem.order_id takes Order::Id, Integer, or String, not Customer::Id.
```

The first names a column or an association the model does not have, with the closest name it does have. The second names a value of a type the column does not take. Every other diagnostic is printed as Steep wrote it. The receiver must be a model, its relation, or its association proxy as Steep types it: a call on an untyped value is not checked.

## The rules

**Reads and writes.** An attribute has two types: what a read returns, and what an assignment or a query condition accepts. An enum reads its labels as strings and also takes them as symbols. A time reads as `ActiveSupport::TimeWithZone` and also takes a `Time`. A decimal reads as `BigDecimal` and also takes an `Integer`. A query condition also takes nil, an array, and a range of what the column takes.

**Saved records.** A reader assumes a record that was saved. The primary key reads as present, a `NOT NULL` column reads as non-nil, and a required `belongs_to` reads as its record, not nil.

**Custom types.** An attribute type class the app defines is untyped until `config/railscan.rb` declares its Ruby types. Give a class or an RBS type string, or an array of them. A block receives the type object, for a type class that serves many columns:

```ruby
# config/railscan.rb
Railscan.attribute_type "TypedId::Type" do |type|
  { reads: type.id_class, writes: [type.id_class, Integer, String] }
end
Railscan.attribute_type "Money::Type", reads: Money, writes: [Money, Integer]
```

The app still needs RBS for those classes themselves (here `TypedId` and `Money`), as for any class of its own.

**What stays untyped.** A type is exact or `untyped`, never close. `railscan untyped` lists each of these with its reason:

- a JSON or serialized column, which has no declared shape;
- an attribute type railscan does not know, such as a type of the app's own or of an adapter, until `config/railscan.rb` declares it;
- an attribute with no column, such as a virtual `attribute`;
- the keys of a store and an Active Storage attachment, whose methods are written to take and return `untyped`;
- a polymorphic association, and an association whose model railscan does not read: an abstract class, a model with no table, or a model outside `app/models`, such as an Active Storage attachment;
- a composite primary key, or none;
- an enum whose model was loaded before railscan could read the enum's options, such as from an initializer;
- a column whose name RBS cannot spell as a keyword, such as `first name`: conditions and assignments leave it out.

The signatures also leave these untyped by design: the attributes of `build_x` and `create_x`, the arguments of a scope, a nested condition on an association or a table, raw SQL, the result of `group`, `sum`, and `average`, `pluck` of more than one column, and the values of an enum's mapping.

railscan reads models under `app/models`. It skips abstract classes and models whose table does not exist.

## How it works

`railscan facts` runs `lib/railscan/reflect.rb` inside the app through `bin/rails runner`, with the app's own bundle. Everything else reads the JSON it writes and never boots the app. `lib/railscan/signatures.rb` turns facts into RBS, and `lib/railscan/project.rb` is the one file that touches Steep.

## Requirements

Ruby 3.3 or later, and Steep 2.1. railscan is tested with Rails 8.1.4.1 and SQLite.

[Japanese](README.ja.md)
