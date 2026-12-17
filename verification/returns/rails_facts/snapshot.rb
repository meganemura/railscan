# frozen_string_literal: true

# Run in a disposable, already configured target with bin/rails runner.
# No calls to application scopes, record constructors, or instance readers.
require "json"
require "digest"
require_relative "store_snapshot"
Rails.application.eager_load!
def describe_method(method, cache)
  path, line = method.source_location
  {owner: method.owner.name, owner_class: method.owner.class.name, file: path&.split("/lib/")&.last, original: method.original_name, line:,
   sha: path && File.file?(path) ? (cache[path] ||= Digest::SHA256.file(path).hexdigest) : nil}
end

snapshot = {}
files = {}
ActiveRecord::Base.descendants.sort_by { _1.name.to_s }.each do |model|
  next unless model.name
  location = Object.const_source_location(model.name)&.first
  next unless location && File.expand_path(location).start_with?("#{Rails.root}/app/")
  if model.abstract_class?
    methods = model.singleton_methods(false).filter_map do |name|
      next unless model.respond_to?(name)
      ["self.#{name}",describe_method(model.public_method(name),files)]
    end.to_h
    snapshot[model.name] = {abstract:true,methods:,rails:Rails.version,sha:Digest::SHA256.file(location).hexdigest}
    next
  end
  next unless model.table_exists?
  model.define_attribute_methods
  associations = {}
  broken_through = {}
  polymorphic = {}
  model.reflect_on_all_associations.each do |reflection|
    if reflection.polymorphic?
      polymorphic[reflection.name] = {macro: reflection.macro, foreign_type: reflection.foreign_type, foreign_key: reflection.foreign_key}
      next
    end
    if (via = reflection.options[:through]) && !model.reflect_on_association(via)
      begin
        reflection.check_validity!
      rescue ActiveRecord::HasManyThroughAssociationNotFoundError => error
        broken_through[reflection.name] = {through:via,error:error.class.name,
          check:describe_method(reflection.method(:check_validity!),files)}
      end
      next
    end
    begin
      associations[reflection.name] = reflection.klass.name
    rescue NameError, ActiveRecord::ActiveRecordError => e
      warn "unresolved #{model.name}.#{reflection.name} (#{e.class})"
    end
  end
  methods = {}
  model.public_instance_methods.each do |name|
    method = model.public_instance_method(name)
    parent = method.super_method
    generated = if parent && parent.owner == model.send(:generated_attribute_methods)
                  "column"
                elsif parent && parent.owner == model.send(:generated_association_methods)
                  "association"
                end
    methods[name] = describe_method(method,files).merge(super_kind: generated,
      attribute: method.owner == model.send(:generated_attribute_methods),
      association: method.owner == model.send(:generated_association_methods))
  end
  model.singleton_methods.each do |name|
    next unless model.respond_to?(name)
    methods["self.#{name}"] = describe_method(model.public_method(name),files)
  end
  delegated = {}
  polymorphic.each_key do |role|
    name = "#{role}_types"
    origin = methods["self.#{name}"]
    next unless origin && origin[:file] == "active_record/delegated_type.rb" && origin[:original].to_s == name
    delegated[role] = model.public_send(name)
  end
  validated_enums = model.defined_enums.filter_map do |key,labels|
    match = model.validators_on(key).find do |validator|
      validator.is_a?(ActiveModel::Validations::InclusionValidator) &&
        validator.options.keys == [:in] && validator.options[:in] == labels.keys
    end
    [key,labels.keys] if match
  end.to_h
  snapshot[model.name] = {validated_enums:,broken_through:,enums: model.defined_enums.transform_values(&:keys), stores: StoreSnapshot.capture(model), primary_key: model.primary_key, table: model.table_name, columns: model.column_names,
                          types: model.attribute_types.transform_values { _1.class.name },
                          associations:, polymorphic:, delegated:, methods:, rails: Rails.version,
                          sha: Digest::SHA256.file(location).hexdigest}
end
raise "empty model snapshot" if snapshot.empty?
File.open(ARGV.fetch(0), "wx") { _1.write(JSON.generate(snapshot)) }
