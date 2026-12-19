# frozen_string_literal: true
require_relative "indexed_numeric"

module IndexedRecord
  module_function

  # A call-specific premise on elements, independent of the value argument.
  def derive(indexed,premise)
    return unless indexed && indexed[:method] == :update! && premise && premise[:hold] == [] &&
      premise[:boot] == indexed[:gap][:proof][:boot] && premise[:dependencies]&.any? &&
      premise[:edge] == indexed[:gap][:proof][:context][:edge] && premise[:closed] == true &&
      premise[:stable_elements] == true
    classes = premise[:classes]
    return unless classes&.any? && classes.uniq.size == classes.size
    field = indexed[:key]
    evidence = classes.map do |klass|
      return unless klass.name && klass < ActiveRecord::Base && !klass.abstract_class?
      klass.define_attribute_methods
      update = klass.instance_method(:update!)
      return unless update.owner == ActiveRecord::Persistence && klass.public_method_defined?(:update!)
      col = klass.columns_hash[field]
      return unless col && col.type == :float
      codec = klass.type_for_attribute(field)
      return unless codec.instance_of?(ActiveModel::Type::Float)
      impl = klass.instance_method("#{field}=")
      return unless impl.owner.equal?(klass.send(:generated_attribute_methods)) && klass.public_method_defined?("#{field}=")
      [klass.name,klass.table_name,col.sql_type,codec.class.name,update.source_location,impl.source_location]
    end
    {indexed:,element:classes.map { "::#{_1.name}" }.sort.join(" | "),evidence:,
      premise:premise.merge(classes:classes.map(&:name)),cast:"::Float",verified:false,
      requires:"exact element classes at yield, standard ActiveRecord update and attribute assignment, successful finite numeric cast; no post-callback read claim"}
  end
end
