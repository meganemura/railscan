require "active_model"
class ValidationProbe
  include ActiveModel::Validations
  include ActiveModel::Validations::Callbacks
  attr_accessor :replacement
  validates :replacement, length: {maximum: 255}
  def initialize
    @replacement="ok"
  end
end
class ChangingProbe < ValidationProbe
  after_validation { self.replacement=nil }
end
class AbortedProbe < ValidationProbe
  before_validation { self.replacement=nil; throw :abort }
end
out=[ValidationProbe,ChangingProbe,AbortedProbe].map do |klass|
  record=klass.new
  raise if record.replacement.blank?
  [record.valid?,record.errors.any?,record.replacement]
end
p out
raise unless out==[[true,false,"ok"],[true,false,nil],[false,false,nil]]
