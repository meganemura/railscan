# frozen_string_literal: true

# An amount in cents.
class Money
  attr_reader :cents

  def initialize(cents)
    @cents = cents
  end

  def +(other) = Money.new(cents + other.cents)

  def ==(other) = other.is_a?(Money) && other.cents == cents

  class Type < ActiveModel::Type::Value
    def type = :integer

    def cast(value)
      case value
      when Money then value
      when Integer then Money.new(value)
      end
    end

    def serialize(value) = cast(value)&.cents

    def deserialize(value) = value.nil? ? nil : Money.new(Integer(value))
  end
end
