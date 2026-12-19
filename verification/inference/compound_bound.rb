# frozen_string_literal: true
module CompoundBound
  module_function

  # Preserve container boundaries. Never turn Array[T] into Array[T?]
  # merely because a key can be absent in the containing hash.
  def closed?(type)
    case type
    when RBS::Types::ClassInstance
      name = type.name.to_s
      return false unless name.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      arity = {"::Array"=>1,"::Hash"=>2}.fetch(name,0)
      type.args.size == arity && type.args.all? { closed?(_1) }
    when RBS::Types::Optional
      closed?(type.type)
    when RBS::Types::Union, RBS::Types::Tuple
      !type.types.empty? && type.types.all? { closed?(_1) }
    when RBS::Types::Record
      !type.all_fields.empty? && type.all_fields.values.all? { |field,_| closed?(field) }
    when RBS::Types::Bases::Bool, RBS::Types::Bases::Nil
      true
    else
      false
    end
  end

  def missing(type)
    return unless closed?(type)
    return type.to_s if RBS::Types::Optional === type || RBS::Types::Bases::Nil === type
    RBS::Types::Optional.new(type:type,location:nil).to_s
  end
end
