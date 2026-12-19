# Ruby equality itself does not guarantee a boolean.
class CustomEquality
  def ==(_value)
    :not_a_boolean
  end
end

def compare(value)
  value == "1"
end

raise unless [nil,1,"1","0",[],{},true,false].map { compare(_1) }.uniq.sort_by(&:to_s) == [false,true]
raise unless compare(CustomEquality.new) == :not_a_boolean
