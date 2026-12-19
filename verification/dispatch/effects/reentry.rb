require_relative "transfer"

# The same source can be loaded in both environments. In the second one
# a callback can invoke the existing private writer, even with a fresh arg.
def reenter(src, mode)
  scope = Module.new
  scope.module_eval(src)
  seen = []
  relay = scope::Relay.new
  relay.define_singleton_method(:consume) { |x| seen << (x == :external ? :external : [:constructor,:Token]) }
  callback = relay.method(:field)
  relay.define_singleton_method(:escape) do |array|
    array << :external
    callback.call(:external) if mode == :argument_and_fields
  end
  relay.start(:external, true)
  seen
end

scan = 'a.each { |x| consume(x) }'
scenarios = {
  field_alias: ["leak([]); #{scan}", [true,false]],
  detached: ["@held=[]; leak([]); #{scan}", [true,true]],
  direct_root: ["@held=[]; leak(b); #{scan}", [false,false]],
  local_rebound: ["a=[]; leak(a); b.each { |x| consume(x) }", [true,false]],
  captured_iterator: ["a.each { |x| consume(x); leak([]) if a.length == 1 }", [true,false]],
  post: ["#{scan}; leak([])", [true,true]],
  reread: ["#{scan}; leak([]); #{scan}", [true,false]],
  new_object: ["leak(a); a=[Token.new]; #{scan}", [true,true]]
}
counts = Hash.new(0)
scenarios.each do |name,(code,wanted)|
  src = program(code)
  [:argument,:argument_and_fields,:unknown].each_with_index do |mode,i|
    p = EffectPath.new(table(src), escape: mode).run(:start,:external,:true)
    keep = report(src,"#{name}_#{mode}",[p],:Token)
    raise name.to_s unless keep == wanted.fetch(i,false)
    counts[mode] += 1 if keep
    if mode == :unknown
      raise unless p[:gap] == "unknown callback"
    else
      seen = reenter(src,mode)
      raise name.to_s unless keep == !seen.include?(:external)
      raise if keep && p[:events].select { _1.first == :observe }.map(&:last) != seen
    end
  end
end
warn counts.inspect
