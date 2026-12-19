# frozen_string_literal: true
require "tmpdir"
require "rbs"
require "json"

rows = ARGF.each_line.map { JSON.parse(_1) }
relations = rows.filter_map { _1["relation"] }
classes = relations.to_h { |r| ["::" + r.fetch("owner"),r] }
raise "duplicate owners" unless classes.size == relations.size && classes.any?
namespaces = classes.keys.flat_map do |owner|
  parts = owner.delete_prefix("::").split("::")
  (1...parts.size).map { "module ::#{parts.take(_1).join("::")}\nend\n" }
end
Dir.mktmpdir do |root|
  path = Pathname(root) + "records.rbs"
  path.write(namespaces.uniq.join + rows.filter_map { _1["candidate"] }.join)
  loader = RBS::EnvironmentLoader.new
  loader.add(path:)
  env = RBS::Environment.from_loader(loader).resolve_type_names
  builder = RBS::DefinitionBuilder.new(env:)
  types = env.class_decls.keys.to_h { [_1.to_s,_1] }
  checked = 0
  classes.each do |owner,record|
    name = types.fetch(owner)
    methods = builder.build_instance(name).methods
    builder.build_singleton(name).methods.fetch(:new)
    record.fetch("getters").each do |getter,parameter|
      signatures = methods.fetch(getter.to_sym).method_types
      index = record.fetch("params").index(parameter)
      type = signatures.first.type.return_type
      raise "#{owner}##{getter}" unless signatures.one? && RBS::Types::Variable === type && type.name == :"Value#{index}"
      checked += 1
    end
  end
  puts JSON.generate(files:rows.size,owners:classes.size,fetch:rows.sum { _1.fetch("sites").size },checked:)
end
