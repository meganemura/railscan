# Record finders

What a model, its relation, or its collection gives from `first`, `last`, and `take`: `Order.first`, `customer.orders.last`, `Order.where(paid: true).take(3)`.

## What the gem ships

The types are the ones the gem ships (`gives`), for the relation class and the collection class that Active Record makes for each model, and for the model's own object:

- `first!`, `last!` and `take!` take no arguments. They call the matching finder and raise `ActiveRecord::RecordNotFound` when it gives nil. Even on a collection, the raising method comes from `FinderMethods`.
- Without a count, each gives one record of the model, or nil when no row is found.
- With a count, each gives an Array of the model's records, empty when no row is found, never a relation.

The relation answers each of them with the def of `ActiveRecord::FinderMethods`. The collection answers `first` with the same def, and `last` and `take` with defs of `ActiveRecord::Associations::CollectionProxy`, which may load the collection and then call the relation's def. The model's own object hands the call to `all` with the delegate line of `ActiveRecord::Querying`.

Where a premise does not hold, or the app holds another method under the name, the method is untyped, with the reason that `sigfactory untyped` lists. The query methods that sigfactory writes from its own registry do not write it there, because that type stands on the same bodies.

The pipeline types `first` on its own sheets through the query conditions contract, so this contract writes nothing there.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record: `first`, `last`, `take`, and the private methods they call (`find_nth`, `find_nth_with_limit`, `find_last`, `find_take`, `find_take_with_limit`), the relation's `records`, and the collection's `last`, `take`, and `find_nth_with_limit`. Its delegate line in `querying.rb` is held by its digest, with the two methods of Active Support that make a method from a `delegate` line.
- `record_finders_conformance.rb` runs on the booted application. On tables of its own, it runs each finder with and without a count on a relation, a loaded relation, a relation with a limit, a collection, a loaded collection, and the model's class, on rows and on none. It also checks which def answers each name on each of them.

## What it assumes

- A model's relation class, its collection class, and its own object answer `first`, `last`, and `take` with Active Record's own defs. The gem withholds the type where the app holds another.

The contract has no Lean model: the types it gives are one record or nil, and an Array, which the conformance sees on each receiver.

## Looking up a row by its columns

The registry builds the arguments from each model. The contract checks
the result of the method that answers on each receiver. On a relation,
`find_by` calls `take` and can give nil. Its raising form calls `take!`.
A model can use a cached statement or fall through to the relation.
The cache gives the first result or nil. The raising form raises when
there is no row. On each receiver `exists?` answers true or false.

## Looking up keys

One key gives a record or raises. An array of keys gives an array of
records on a model or relation. Separate keys can give one record after
Rails removes duplicates. On a loaded collection with an inverse,
the scan for one missing key in an array can return an array holding
nil. The gem leaves those last two results untyped. With a block,
Enumerable finds a matching record or gives nil.
