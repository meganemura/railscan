# Query builders

The registry checks column and association names for each model.
The result is a relation of that model. A class delegates to all.
A collection delegates to its scope. A relation makes another relation
and calls a method ending in ! that updates the query and returns self.

The conformance builds its own shelf and book. It checks the model and
the rows on each receiver, including a collection before and after loading.
It does not claim that a query loads a particular association.

Some versions pass the arguments as one array to a separate method.
The contract checks that method wherever the library defines it.

With no arguments, where wraps a relation in a chain. Each model has
its own interface for the chain because the columns and associations
differ. Ruby uses one class for all these chains. The gem checks the
methods on that class and the initializer that stores the relation.
