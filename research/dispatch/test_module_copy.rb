require "rubygems/package"
require "tmpdir"
require_relative "gem_keys"

Dir.mktmpdir do |root|
  raise unless Digest::SHA256.file(ARGV.fetch(0)).hexdigest=="8235c1d08f0c461bedcff4413bbeba888173e5b09e1332ae951c98f0ee460dcc"
  archive=Gem::Package.new(ARGV.fetch(0))
  raise unless archive.spec.full_name=="rack-3.2.9"
  archive.extract_files(root)
  $LOAD_PATH.unshift(root+"/lib")
  require "rack/utils"
  path="lib/rack/utils.rb"
  file=root+"/"+path
  methods=Sigfactory::Bodies.of(File.read(file)).select{|m|m.key.match?(/#(?:escape|escape_path)@/)}
  raise unless methods.size==2
  expected=methods.to_h{|m|["rack #{path} #{m.key}",m.digest]}
  specs={"rack"=>Struct.new(:full_gem_path,:version).new(root,"3.2.9")}
  asked=[{"gem"=>"rack","path"=>path,"keys"=>methods.map(&:key)}]
  read=-> {GemKeys.inspect_run(asked,root,specs,expected)}
  p read.call
  raise unless read.call.values==[:active,:active]
  seen={}
  TracePoint.new(:call){|t| (seen[file]||={})[t.lineno]=true if t.path==file}.enable { Rack::Utils.escape("a b") }
  lock=expected.transform_values{|d|{"reviewed"=>{d=>true}}}
  part=RunEvidence.part(seen,lock:,roots:[[root+"/","rack"]],reached:expected)
  p GemKeys.witnessed(read.call,expected,[part])
  keys=expected.keys
  gate=-> { [:escape,:escape_path].map{|n|GemKeys.copy_gate(Rack::Utils,n,keys.find{|k|k.include?("##{n}@")},file,read.call)} }
  p gate.call
  raise unless gate.call==[:matching_copy,:matching_copy]
  original=Rack::Utils.method(:escape)
  epoch=1
  enter=->(&work) { GemKeys.trace_copy(Rack::Utils,:escape,keys.first,file,read,-> { epoch },&work) }
  host=Class.new { include Rack::Utils }.new
  Rack::Utils.singleton_class.alias_method(:other_escape,:escape)
  results=[
    enter.call { Rack::Utils.escape("a b") },
    enter.call { host.send(:escape,"a b") },
    enter.call { Rack::Utils.other_escape("a b") },
    enter.call { Rack::Utils.escape_path("a b") },
    enter.call { Thread.new { Rack::Utils.escape("a b") }.value },
    enter.call { Fiber.new { Rack::Utils.escape("a b") }.resume },
    enter.call { Rack::Utils.escape("a b"); epoch+=1 }
  ]
  p results
  raise unless results==[:entered,*Array.new(5,:unobserved),:withdraw]
  # Both endpoints are identical. Only a generation covering both writes
  # distinguishes the intermediate dispatch from an unchanged run.
  change=->(tracked) do
    enter.call do
      Rack::Utils.escape("before")
      Rack::Utils.singleton_class.class_eval { def escape(s); :changed; end }
      epoch+=1 if tracked
      raise unless Rack::Utils.escape("during")==:changed
      Rack::Utils.singleton_class.define_method(:escape,original)
      epoch+=1 if tracked
      raise unless Rack::Utils.escape("after")=="after"
    end
  end
  raise unless change.call(false)==:entered
  raise unless change.call(true)==:withdraw
  changes=[]
  hook=Module.new do
    define_method(:singleton_method_added) do |name|
      if name==:escape
        changes << name
        epoch+=1
      end
      super(name)
    end
    private :singleton_method_added
  end
  Rack::Utils.singleton_class.prepend(hook)
  raise unless change.call(false)==:withdraw && changes.size==2
  # A visibility change does not fire singleton_method_added.
  toggle=->(mod) do
    mod.private_class_method(:escape)
    raise if mod.respond_to?(:escape)
    mod.public_class_method(:escape)
  end
  trial=->(mod) { enter.call { Rack::Utils.escape("x"); toggle.call(mod) } }
  raise unless trial.call(Rack::Utils)==:entered && changes.size==2
  observed=[]
  holder=Rack::Utils.singleton_class
  visibility=TracePoint.new(:c_call) do |event|
    if (event.self.equal?(Rack::Utils) && %i[private_class_method public_class_method].include?(event.method_id)) ||
       (event.self.equal?(holder) && %i[public protected private].include?(event.method_id))
      epoch+=1
      observed << event.method_id
    end
  end
  visibility.enable do
    raise unless trial.call(Rack::Utils)==:withdraw
    raise unless trial.call(Module.new { def self.escape; end })==:entered
    raise unless enter.call {
      Rack::Utils.escape("x")
      holder.send(:private,:escape)
      holder.send(:public,:escape)
    }==:withdraw
  end
  p observed
  # Restricted experiment: synchronous built-in visibility setters only.
  # Recheck public lookup on each return, including partial failures.
  local=TracePoint.new(:c_return) do |event|
    next unless event.self.equal?(Rack::Utils) || event.self.equal?(holder)
    next unless %i[private_class_method public_class_method private protected public].include?(event.method_id)
    epoch+=1 unless holder.public_method_defined?(:escape)
  end
  local.enable do
    raise unless trial.call(Rack::Utils)==:withdraw
    raise unless enter.call {
      Rack::Utils.escape("x")
      Rack::Utils.private_class_method(:escape_path)
      Rack::Utils.public_class_method(:escape_path)
    }==:entered
    raise unless enter.call {
      Rack::Utils.escape("x")
      begin
        Rack::Utils.private_class_method(:escape,:absent_test_method)
      rescue NameError
        raise if Rack::Utils.respond_to?(:escape)
      ensure
        Rack::Utils.public_class_method(:escape)
      end
    }==:withdraw
  end
  raise unless gate.call==[:matching_copy,:matching_copy]
  # Prepend experiment
  # A previously harmless prepend can acquire a definition and lose it
  # again without touching the old owner's method table.
  layer=Module.new
  holder.prepend(layer)
  raise unless gate.call==[:matching_copy,:matching_copy]
  transient=-> do
    enter.call do
      Rack::Utils.escape("before")
      layer.module_eval { def escape(s); :layer; end }
      raise unless Rack::Utils.escape("during")==:layer
      raise unless gate.call==[:shadowed,:matching_copy]
      layer.remove_method(:escape)
    end
  end
  raise unless transient.call==:entered
  observer=Module.new
  [:method_added,:method_removed,:method_undefined].each do |event|
    observer.define_method(event) do |name|
      epoch+=1 if name==:escape
      super(name)
    end
    observer.send(:private,event)
  end
  layer.singleton_class.prepend(observer)
  raise unless transient.call==:withdraw
  raise unless enter.call {
    Rack::Utils.escape("x")
    layer.module_eval { def unrelated; end }
    layer.remove_method(:unrelated)
  }==:entered
  Rack::Utils.singleton_class.class_eval("def escape(s); :other; end",file,original.source_location.last)
  raise unless Rack::Utils.method(:escape).source_location==original.source_location
  calls=[]
  raise unless enter.call { calls << Rack::Utils.escape("a b") }==:unverified && calls==[:other]
  raise unless gate.call==[:displaced,:matching_copy]
  Rack::Utils.singleton_class.class_eval { def escape(s); :different; end }
  raise unless read.call.values==[:active,:active]
  p Rack::Utils.escape("a b")
  raise unless gate.call==[:displaced,:matching_copy]
  Rack::Utils.singleton_class.send(:private,:escape_path)
  raise unless gate.call==[:displaced,:unverified]
end
