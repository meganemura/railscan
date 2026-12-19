require_relative "path"

# Only run reviewed fixture generators. Never eval arbitrary repo input.
def fixture(path, sha)
  text = File.binread("tmp/#{path}")
  raise unless Digest::SHA1.hexdigest("blob #{text.bytesize}\0#{text}") == sha
  text
end

def samples
  one = fixture("effects1/yield_classes.rb", "24db5c317f67cd9c9ba985b02ba88be80595448b")
  two = fixture("effects2/yield_shop.rb", "a10d65e39ce1af4c9121e7936e6db4963437fcfc")
  first = eval(one[/^writes = .*?(?=^scope = )/m] + 'source << "end\n"')
  second = eval("distinct = true\n" + two[/^entries = .*?^}/m] + "\n" +
    two[/^  ticket = .*?(?=^  File.write)/m] + "ticket + source")
  [first, second]
end

def table(src)
  parsed = Prism.parse(src)
  raise unless parsed.success?
  parsed.value.statements.body.last.body.body.grep(Prism::DefNode).to_h { [_1.name, _1] }
end

def projection(paths, wanted)
  equations = {}
  deps = []
  gaps = paths.filter_map { _1[:gap] }
  paths.each_with_index do |path, k|
    path[:events].each_with_index do |e, i|
      next unless e.first == :observe
      key = [k, i]
      deps << key
      equations[key] = Inference::Equation.new([e.last], [], [])
    end
  end
  equations[:sink] = Inference::Equation.new([], deps, gaps)
  answer = Inference::ResultGraph.new(equations).solve.fetch(:sink)
  answer.settled? && answer.values == Set[[:constructor, wanted]]
end

def runtime(src, name, *args)
  scope = Module.new
  scope.module_eval(src)
  relay = scope::Relay.new
  seen = []
  relay.define_singleton_method(:consume) { |x| seen << (case x
    when nil then :nil
    when false then :false
    when :external then :external
    else [:constructor, x.class.name.split("::").last.to_sym]
    end) }
  relay.define_singleton_method(:escape) { |a| a << :external }
  begin
    relay.public_send(name, *args)
  rescue RuntimeError
    return [:raised, seen]
  end
  [:normal, seen]
end

def collision(src, name)
  scope = Module.new
  scope.module_eval(src)
  hits = []
  outsider = Object.new
  [:stamp, :mark, :alternate].each { |m| outsider.define_singleton_method(m) { hits << m } }
  scope::ParcelRelay.new.public_send(name, outsider)
  hits
end

def report(src, name, paths, wanted)
  paths.each do |p|
    heap = {}
    rules = []
    p[:events].each_with_index do |(op, _, _, _, r, i, id), j|
      case op
      when :alloc then heap[r] = []
      when :write
        raise unless heap.fetch(r).size == i || (heap.fetch(r).size > i && heap[r][i].nil?)
        heap[r][i] = j
        rules << [j, []]
      when :replace
        raise unless heap.fetch(r).fetch(i) == id
        heap[r][i] = nil
      when :kill then raise unless heap.fetch(r).pop == id
      when :yield
        raise unless heap.fetch(r).fetch(i) == id
        rules << [j, [id]]
      end
    end
    p[:ranks] = Flow.solve(rules)
    raise unless p[:ranks].size == rules.size
  end
  keep = projection(paths, wanted)
  puts JSON.generate(sha256: Digest::SHA256.hexdigest(src), name:, paths:, keep:)
  keep
end

one, two = samples
defs = table(one)
retained = defs.keys.grep(/^run/).count do |name|
  p = EffectPath.new(defs).run(name, :external)
  seen = p[:events].select { _1.first == :observe }.map(&:last)
  raise name.to_s unless [p[:status], seen] == runtime(one, name, :external)
  raise unless ElementOrigin.before_each(defs[name], observer: :consume) == seen.to_set
  report(one, name, [p], :Token)
end
raise unless retained == 10 && defs.size == 31
warn "30 origins and MRI agree, #{retained} retained"

defs = table(two)
bad = defs.keys.select do |name|
  observer = :"consume_#{name}"
  src = two.gsub(observer.to_s + "(x)", "consume(x)")
  p = EffectPath.new(table(src)).run(name, :external)
  raise unless p[:status] == :normal
  events = p[:events]
  observed = events.select { _1.first == :observe }.map(&:last)
  raise unless observed == events.select { _1.first == :yield }.map { events.fetch(_1.last).last }
  if [:direct, :copied, :during, :captured].include?(name)
    raise unless ElementOrigin.observed(defs[name], observer:) == observed.to_set
  end
  keep = report(src, name, [p], :ParcelTicket)
  before = collision(two, name)
  after = collision(two.gsub("stamp", "mark"), name)
  raise unless keep == before.empty?
  before != after
end
raise bad.inspect unless bad == [:direct, :copied, :during, :captured]
warn "collision #{bad.inspect}"
