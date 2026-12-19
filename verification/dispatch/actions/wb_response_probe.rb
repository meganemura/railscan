# Synthetic normal and swallowed-rollback executions; no application boot.
class RollbackProbe < StandardError; end
def transaction
  yield
rescue RollbackProbe
  nil
end
Item=Struct.new(:raw_token)
calls=[]
[false,true].each do |rollback|
  first,second=transaction do
    raise RollbackProbe if rollback
    [Item.new("one"),Item.new("two")]
  end
  calls << [first.class,second.class]
  begin
    pair=[first.raw_token,second.raw_token]
    raise if rollback || pair!=%w[one two]
  rescue NoMethodError => err
    raise unless rollback && err.receiver.nil? && err.name==:raw_token
  end
end
raise unless calls==[[Item,Item],[NilClass,NilClass]]
p calls
