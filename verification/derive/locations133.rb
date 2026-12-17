# frozen_string_literal: true
# Run after the same Rails boot as facts collection. Never autoload new constants.
require "json"
require "digest"
root = File.realpath(Rails.root.to_s)
out = {}
JSON.parse(File.read(ENV.fetch("BRIDGE_FACTS"))).fetch("namespaces").each do |n|
  owner = n.fetch("name")
  mod = owner.split("::").reject(&:empty?).reduce(Object) do |parent,name|
    break unless parent.is_a?(Module) && parent.const_defined?(name,false) && !parent.autoload?(name,false)
    parent.const_get(name,false)
  end
  next unless mod.is_a?(Module) && mod.name == owner
  n.fetch("defined_methods").each do |m|
    single,name = m.fetch_values("singleton","name")
    lookup = single ? mod.singleton_class : mod
    method = lookup.instance_method(name)
    next unless method.owner.equal?(lookup)
    file,line = method.source_location
    next unless file && File.file?(file)
    path = File.realpath(file)
    next unless path.start_with?("#{root}/")
    out[JSON.generate(["::#{owner}",single,name])] = [path.delete_prefix("#{root}/"),line,Digest::SHA256.file(path).hexdigest]
  rescue NameError, TypeError
    next
  end
rescue NameError, TypeError
  next
end
File.open(ENV.fetch("BRIDGE_LOCATIONS"),"wx") { _1.puts JSON.generate(out) }
