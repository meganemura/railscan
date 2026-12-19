require_relative "wb_bound_graph"
raise unless BoundGraph.emit(ENV.fetch("BOUND_HOLD","").split(",").map(&:to_sym))[:success]
# Only the successful reflection edge. No global public_send specialization.
module DispatchBound
  run,sig=ARGV.first,ARGV.fetch(2)
  DSL="98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc"
  def self.check(path,sha)
    raise path unless Digest::SHA256.file(path).hexdigest==sha
  end
  check(ENV.fetch("DISPATCH_BOUND"),"9a0ce2c6fa6265e347dabc2e386bf9e9685320e9b8a44676d9490442a1953c47")
  check(run+"/app/models/page.rb","4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde")
  check(sig+"/page.rbs","00882e23df2e4730ed85f43a02ab5e82c77b763fc53433c238d6473f003c339f")
end
