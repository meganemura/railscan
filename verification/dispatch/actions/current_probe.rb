class Writer
  attr_accessor :user
  def session=(s)
    @session = s
    self.user = s.user if s
  end
end
s = Struct.new(:user).new(Object.new)
obj = Writer.new
raise unless (obj.session = s).equal?(s)
raise unless obj.public_send(:session=,s).equal?(s.user)
s.user = nil
raise unless obj.public_send(:session=,s).nil?
