require "digest"
require "json"
require_relative "../../lib/sigfactory/definitions"
require_relative "../../verification/dependencies/method_digests"
require_relative "../../verification/dependencies/active_definitions"
require_relative "../../verification/dependencies/run_evidence"

module GemKeys
  module_function

  def hash_of(obj)
    Digest::SHA256.hexdigest(JSON.generate(obj))
  end

  # Caller supplies the complete archive manifest, including non-Ruby inputs.
  def tree(files)
    raise if files.empty?
    hash_of(files.sort.map do |path, bytes|
      bodies = path.end_with?(".rb") ? Sigfactory::Bodies.of(bytes).map { |m| [m.key,m.digest] } : []
      [path,Digest::SHA256.hexdigest(bytes),bodies]
    end)
  end

  # Only for app-specialized lemmas. The producer must rebuild the complete
  # inventory and certify closure independently of the lemma being keyed.
  def call_set(scope)
    lock, closure, calls = scope.fetch_values(:lock,:closure,:calls)
    raise unless scope[:complete].equal?(true) && calls.is_a?(Array) && !calls.empty?
    rows = calls.map do |call|
      raise unless call[:checked].equal?(true)
      call.fetch_values(:site,:context,:target,:arguments,:evidence)
    end
    raise unless ([lock,closure]+rows.flatten(1)).all? { |s| String === s && !s.strip.empty? }
    raise unless rows.map { |r| r.take(3) }.uniq.size == rows.size
    hash_of(["app-calls-v1",lock,closure,rows.sort])
  end

  def keys(graph, versions)
    runtime = versions.fetch_values(:ruby,:rbs,:core,:stdlib,:sigfactory)
    raise if runtime.any? { |s| s.to_s.empty? }
    done = {}
    visit = lambda do |id, stack|
      raise "cycle" if stack.include?(id)
      done[id] ||= begin
        node = graph.fetch(id)
        name, version, source = node.fetch_values(:name,:version,:tree)
        raise if [name,version,source].any? { |s| s.to_s.empty? }
        deps = node.fetch(:deps).sort.map do |child|
          digest = graph.fetch(child).fetch(:rbs)
          raise if digest.to_s.empty?
          [child, digest, visit.call(child, stack+[id])]
        end
        base = hash_of(["dispatch-v1",runtime,name,version,source,deps])
        node.key?(:app) ? hash_of(["specialized-v1",base,call_set(node.fetch(:app))]) : base
      end
    end
    graph.each_key { |id| visit.call(id,[]) }
    done
  end

  def inspect_run(asked, root, specs, expected)
    rows = Sigfactory::Definitions.read(asked,root,specs)
    lock = expected.transform_values { |digest| {"reviewed"=>{digest=>true}} }
    roots = specs.map { |name,s| [File.realpath(s.full_gem_path)+"/",name] }.sort_by { -_1.first.size }
    part = RunEvidence.part({},lock:,roots:,reached:expected)
    states = part.fetch("findings").to_h { |key,state,_| [key,state] }
    expected.to_h do |key,digest|
      hits = rows.select { |r| r.values_at(:gem,:path,:key).join(" ") == key }
      active = hits.one? && hits.first[:state]=="active" && digest && hits.first[:digest]==digest && states[key]=="active"
      [key,active ? :active : [hits.map { |r| r[:state] },states[key],:withdraw]]
    end
  end

  def witnessed(states,expected,parts)
    methods,unknown,findings,conflicts = RunEvidence.merge(parts)
    return [] unless unknown.zero? && conflicts.empty?
    active = findings.select { |f| f.state=="active" }.map(&:key)
    active.select { |k| states[k]==:active && expected[k] && methods[k]==expected[k] }
  end

  # Each alternative is a complete conjunction of method dependencies.
  def supported(states, proofs)
    live = states.select { |_,v| v==:active }.keys
    raise unless (live & proofs.keys).empty?
    loop do
      add = proofs.select { |_,alts| alts.any? { |deps| !deps.empty? && (deps-live).empty? } }.keys-live
      return live.sort if add.empty?
      live.concat(add)
    end
  end
end

module GemKeys
  # MRI only. A copy must still share the exact compiled body, not just the
  # same file and line. This check cannot establish lexical call coverage.
  def self.copy_gate(owner, name, key, path, states)
    return :unverified unless states[key]==:active && defined?(RubyVM::InstructionSequence)
    original=owner.instance_method(name)
    copy=owner.singleton_class.public_instance_method(name)
    return :shadowed unless original.owner.equal?(owner) && copy.owner.equal?(owner.singleton_class)
    file,line=original.source_location
    return :unverified unless file && File.identical?(file,path)
    body=MethodDigests.around(File.read(path),line)
    return :unverified unless body && key.split(" ",3).last==body.key &&
      body.key.sub(/@\d+$/,"")=="#{owner.name}##{name}"
    code=RubyVM::InstructionSequence.of(original)
    code && code.equal?(RubyVM::InstructionSequence.of(copy)) ? :matching_copy : :displaced
  rescue NameError, SystemCallError
    :unverified
  end
end

module GemKeys
  # Scoped to one synchronous, successful conformance and one stable epoch.
  # Returns a necessary entry witness, never a proof of normal return.
  def self.trace_copy(owner, name, key, file, read, epoch)
    before = epoch.call
    unless before.is_a?(Integer) && copy_gate(owner,name,key,file,read.call)==:matching_copy
      yield
      return :unverified
    end
    target = owner.public_method(name)
    holder = owner.singleton_class
    count = 0
    thread, fiber = Thread.current, Fiber.current
    trace = TracePoint.new(:call) do |event|
      next unless Thread.current.equal?(thread) && Fiber.current.equal?(fiber)
      next unless event.self.equal?(owner) && event.defined_class.equal?(holder)
      next unless event.method_id==name && event.callee_id==name
      count += 1
    end
    trace.enable(target: target, target_thread: Thread.current) { yield }
    return :withdraw unless copy_gate(owner,name,key,file,read.call)==:matching_copy
    return :withdraw unless epoch.call==before
    count.positive? ? :entered : :unobserved
  end
end
