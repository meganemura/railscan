# frozen_string_literal: true

# Run in a disposable, already configured target with bin/rails runner.
# No calls to application scopes, record constructors, or instance readers.
require "json"
require "digest"
Rails.application.eager_load!
def describe_method(method)
  path, line = method.source_location
  {owner: method.owner.name, original: method.original_name, line:,
   sha: path && File.file?(path) ? Digest::SHA256.file(path).hexdigest : nil}
end

snapshot = {}
ActiveRecord::Base.descendants.sort_by { _1.name.to_s }.each do |model|
  next if !model.name || model.abstract_class? || !model.table_exists?
  location = Object.const_source_location(model.name)&.first
  next unless location && File.expand_path(location).start_with?("#{Rails.root}/app/")
  model.define_attribute_methods
  associations = {}
  model.reflect_on_all_associations.each do |reflection|
    next if reflection.polymorphic?
    begin
      associations[reflection.name] = reflection.klass.name
    rescue NameError, ActiveRecord::ActiveRecordError => e
      warn "unresolved #{model.name}.#{reflection.name} (#{e.class})"
    end
  end
  methods = {}
  model.public_instance_methods.each do |name|
    method = model.public_instance_method(name)
    methods[name] = describe_method(method)
  end
  model.singleton_methods.each do |name|
    next unless model.respond_to?(name)
    methods["self.#{name}"] = describe_method(model.public_method(name))
  end
  snapshot[model.name] = {table: model.table_name, columns: model.column_names,
                          types: model.attribute_types.transform_values { _1.class.name },
                          associations:, methods:, rails: Rails.version,
                          sha: Digest::SHA256.file(location).hexdigest}
end
raise "empty model snapshot" if snapshot.empty?
File.open(ARGV.fetch(0), "wx") { _1.write(JSON.generate(snapshot)) }
