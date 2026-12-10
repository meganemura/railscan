# Changelog

## [Unreleased]

First version. railscan reads a booted Rails app's models and writes RBS that names every column and association.

- `railscan facts` boots the app in a child process with the app's own bundle and writes `.railscan/facts.json`: each model's columns with the type a read returns and the types an assignment or a condition accepts, its associations, enums, and scopes, and what stays untyped with the reason.
- `railscan rbs` writes one file per model under `sig/railscan/`: attribute, dirty-tracking, association, enum, and scope methods, and the query methods with a keyword per column, a literal per column name, and a symbol per association. It reads the app again only when the schema, a model, `config/railscan.rb`, or `Gemfile.lock` changed, and removes the file of a model that is gone.
- `railscan check` type checks the app with its Steepfile and says a misspelled column or association, and a value of a type the column does not take, in the model's words. `--json` prints one object per diagnostic, and `--frozen` fails on stale facts or signatures without booting the app.
- `railscan untyped` lists what stays untyped, why, and the fix where there is one. The keys of a store and Active Storage attachments get methods that take and return `untyped`, so a call to one is not a missing method.
- `config/railscan.rb` declares the Ruby types of the app's own attribute types with `Railscan.attribute_type`.
- `railscan rbs` also writes a skeleton of every class and module the app's autoloaders load from inside the app's root (not `vendor/`, tests, or initializers): its superclass, its mixins, its constants, and each method its own files define with its visibility and parameters, every type `untyped`. A `Data` or `Struct` class gets its readers, writers, and both forms of `new`; a module gets the nearest class its includers share as its self type; a concern's `included` block runs with that class as self. One file per class or module.
- What the app's own signature files (`sig/**/*.rbs` outside `sig/railscan/`, so rbs-inline's `sig/generated/` too) declare, railscan does not write, for a model's methods as well. A file that does not parse stops `railscan rbs` with its path and the parser's message, and nothing is written. `railscan rbs` now needs the Steepfile, to read the library signatures it names.
- Every Ruby file the app's autoloaders load is an input of the facts, and so is `config/application.rb`. A change to one of the app's signature files, the Steepfile, or `rbs_collection.lock.yaml` rewrites the signatures without booting the app, and `--frozen` names it.
- `railscan untyped` also lists what a skeleton leaves out, and `--json` names the class or module of each entry `owner` (it was `model`).
- The facts format is 2: `namespaces` replaces `abstract_classes`.
- `railscan baseline` writes `.railscan/baseline.json`: every diagnostic railscan did not rewrite, by path, id, and message, with a count and no line number. `railscan check` hides what it holds, prints the extra occurrences beyond a count, and says when it holds a diagnostic that no longer occurs; `--frozen` fails on that, and `--no-baseline` prints everything. With a path, `check` judges the baseline for those files only.
- Ruby 3.3 or later and Steep 2.1.
