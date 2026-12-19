# Compare live lookup to a previously trusted baseline inside one boot.
# The trust anchor must precede application overrides.
class WriterGuard
  def initialize(model,attribute)
    @model=model
    @attribute=attribute.to_s
    @selector=:"#{attribute}="
    @generated=model.const_get(:GeneratedAttributeMethods,false)
    @type=model.type_for_attribute(@attribute)
    @expected=lookup(model)
    raise unless @expected.first.owner.equal?(@generated)
  end

  def lookup(klass)
    [klass.instance_method(@selector),klass.instance_method(:_write_attribute),
     ActiveModel::AttributeSet.instance_method(:write_from_user)]
  end

  def status(receiver)
    return :receiver unless receiver.instance_of?(@model)
    return :type unless @model.type_for_attribute(@attribute).equal?(@type)
    return :lookup unless lookup(@model)==@expected
    receiver.public_method(@selector)
    return :singleton unless @expected.first(2).all?{|m|receiver.method(m.name).owner.equal?(m.owner)}
    :active
  rescue NameError
    :missing
  end
end
