# frozen_string_literal: true

# The id of one record, as a class per table, so an order's id is not a
# customer's. A plain Integer or a digit String is cast at the door.
class TypedId
  attr_reader :value

  def self.[](value) = new(value)

  def self.type = @type ||= Type.new(self)

  def initialize(value)
    @value = value
  end

  def ==(other) = other.instance_of?(self.class) && other.value == value
  alias eql? ==

  def hash = [self.class, value].hash

  def to_s = value.to_s

  class Type < ActiveModel::Type::Value
    attr_reader :id_class

    def initialize(id_class)
      @id_class = id_class
      super()
    end

    def type = :integer

    def cast(value)
      case value
      when nil then nil
      when TypedId
        raise TypeError, "#{value.inspect} given where a #{id_class.name} belongs" unless value.instance_of?(id_class)

        value
      when Integer then id_class[value]
      when /\A\d+\z/ then id_class[Integer(value, 10)]
      end
    end

    def serialize(value) = cast(value)&.value

    def deserialize(value) = value.nil? ? nil : id_class[Integer(value)]
  end
end
