# Evaluation context and retained calls

Use the isolated shop setup and 1523 files described in permit.md.
The scripts evaluate only synthetic fixtures in separate Ruby processes.
Never evaluate expressions in a binding supplied by an application.

~~~sh
ruby verification/dispatch/callback_census.rb $(git ls-files 'test/fixture/shop/app/**/*.rb')
shopt -s globstar
ruby verification/dispatch/callback_census.rb tmp/shopbundle/ruby/3.4.0/gems/*/lib/**/*.rb
cd test/fixture/shop
export RAILS_ENV=test DATABASE_URL=sqlite3::memory:
for f in binding_probe callback_probe; do
  bundle exec ruby -r ./config/environment "../../../verification/dispatch/$f.rb" ../../../tmp/one || exit
done
~~~

On MRI 3.4.8 the same source, filename, first line, eval instruction and
serialized clean instruction arrays produced ordinary, refined and ordinary
calls. The compile event binding showed no refinement in all three cases.
The clean entry binding distinguished the nine observed calls. This is a
counterexample to trusting the compile event. Entry instrumentation cannot
prove that future entries have been covered. A retained Method, its Proc
and an UnboundMethod still invoked the older body after restoration.
A fresh send, a symbol proc for clean and public_send used the restored body.

In callback_probe true means the foreign outcome. Each row names the
creation scope, callback form and forwarding scope. Its three columns are
direct call, yield in plain code and yield under using. For a symbol proc
the invocation scope mattered. For a bound method or a lambda the creation
scope mattered in this example. Across two creation and two forwarding
scopes this gives 36 observations. Four more pass a literal symbol rather
than a preconstructed proc. Refined forwarding into plain yield returned
the foreign value for the literal, the standard container for the proc.
MRI [vm_args.c](https://github.com/ruby/ruby/blob/v3_4_8/vm_args.c#L1116)
handles an actual Symbol specially when its to_proc is basic. A refinement
table can be captured there. Do not desugar these forms into one edge.

Keep the conversion site and form, captured method generation, invocation
frame and possible lexical contexts in any proof of callback dispatch.
Unresolved conversion or invocation leaves the edge open. No observation
here adds a contract or proves a type. The syntax census uses installed
lib files, not the earlier full archive population.
