# Optional research runner. No changes to production signatures or facts.
require "json"
require "digest"

module ViewSnapshot
  module_function

  def candidates(facts)
    methods = facts.fetch("namespaces").to_h do |space|
      names = space.fetch("defined_methods").filter_map do |m|
        m.fetch("name") if m.fetch("visibility")=="public" && !m.fetch("singleton")
      end
      [space.fetch("name"),names]
    end
    facts.fetch("views").flat_map do |view|
      view.fetch("helpers").flat_map do |owner|
        methods.fetch(owner,[]).map{|name|[view.fetch("owner").delete_prefix("::"),owner,name]}
      end
    end.uniq.sort
  end

  def constants(names)
    index = {}
    get_name = Module.instance_method(:name)
    ObjectSpace.each_object(Module) do |mod|
      name = get_name.bind_call(mod)
      next unless names.key?(name)
      index[name] = index.key?(name) ? nil : mod
    end
    index
  end

  def context(klass)
    klass.view_context_class if Class===klass && klass.respond_to?(:view_context_class)
  rescue StandardError, ScriptError
    nil
  end

  def inspect_method(klass, mod, name, digests)
    return ["missing"] unless Module===klass && Module===mod
    return ["hidden"] unless Module.instance_method(:public_method_defined?).bind_call(klass,name)
    ref = Module.instance_method(:public_instance_method).bind_call(mod,name)
    resolved = Module.instance_method(:instance_method).bind_call(klass,name)
    return ["shadow"] unless ref.owner.equal?(mod) && resolved.owner.equal?(mod) && resolved==ref
    file,line = ref.source_location
    return ["no_source"] unless file && File.file?(file)
    sha = digests[file] ||= Digest::SHA256.file(file).hexdigest
    ["match",ref.original_name.to_s,sha,line]
  rescue NameError, SystemCallError, ArgumentError
    ["unknown"]
  end

  def capture(raw)
    facts = JSON.parse(raw)
    keys = candidates(facts)
    names = keys.flat_map{|h,m,_|[h,m]}.to_h{|n|[n,true]}
    index = constants(names)
    hosts = keys.map(&:first).uniq.to_h{|name|[name,context(index[name])]}
    digests = {}
    rows = keys.map do |h,m,n|
      [h,m,n,*inspect_method(hosts[h],index[m],n,digests)]
    end
    {facts:Digest::SHA256.hexdigest(raw),format:facts.fetch("sigfactory"),ruby:RUBY_VERSION,rows:rows}
  end
end

# bin/rails runner loads this file, so $PROGRAM_NAME need not match.
if ENV["SIGFACTORY_VIEW_SNAPSHOT"]
  raise ArgumentError, "expected runner facts request" unless ARGV.size==3
  runner = ARGV.shift
  path = ARGV.fetch(0)
  load File.expand_path(runner)
  data = ViewSnapshot.capture(File.binread(path))
  File.open(ENV.fetch("SIGFACTORY_VIEW_SNAPSHOT"),"wx",0600){|io|io.write(JSON.generate(data))}
end
