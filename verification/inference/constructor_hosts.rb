# frozen_string_literal: true
# Rails runner, in an isolated generated fixture.
require "json"
require "digest"
facts = Rails.root.join(".sigfactory/facts.json")
modules = JSON.parse(facts.read).fetch("namespaces").filter_map do |ns|
  next unless ns["kind"] == "module"
  mod = ns["name"].split("::").reduce(Object) do |parent,key|
    break unless Module === parent && parent.const_defined?(key,false) && !parent.autoload?(key,false)
    parent.const_get(key,false)
  end
  [mod,[]] if Module === mod && mod.name == ns["name"]
end.to_h
ObjectSpace.each_object(Class) do |klass|
  next if klass.singleton_class? || !klass.name
  (klass.singleton_class.ancestors & modules.keys).each { modules[_1] << klass.name }
end
hosts = modules.to_h { |m,classes| [m.name,classes.uniq.sort] }
File.open(ENV.fetch("CTOR_HOSTS"),"wx") { _1.write(JSON.generate({facts:Digest::SHA256.file(facts).hexdigest,hosts:})) }
