# frozen_string_literal: true

module StoreSnapshot
  def self.capture(model)
    return [] unless model.respond_to?(:typed_stores) && model.typed_stores
    model.typed_stores.flat_map do |column, dsl|
      dsl.fields.filter_map do |key, field|
        accessor = dsl.accessors[key] or next
        roles = {}
        {read: accessor.to_s, prior: "#{accessor}_was", changed: "#{accessor}_changed?"}.each do |role, name|
          next unless model.public_method_defined?(name)
          method = model.public_instance_method(name)
          source, line = method.source_location
          next unless source && File.file?(source) && method.original_name.to_s == name && method.parameters.empty?
          gem = Gem.loaded_specs.values.find { |spec| source.start_with?("#{spec.full_gem_path}/") }
          next unless gem
          roles[role] = { name:, line:, sha: Digest::SHA256.file(source).hexdigest,
                          gem: gem.name, version: gem.version.to_s, file: source.delete_prefix("#{gem.full_gem_path}/") }
        end
        {column:, key:, kind: field.type_sym, array: field.array, null: field.null, roles:}
      end
    end
  end
end
