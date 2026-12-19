require "active_record"
require "active_support/rescuable"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
class Parent164 < ActiveRecord::Base; end
class Child164 < Parent164; end
class Registry164
  include ActiveSupport::Rescuable
end
def chain(name)
  m=Parent164.method(name)
  owners=[]
  while m
    owners << m.owner.name
    m=m.super_method
  end
  owners
end
p chain(:reload_schema_from_cache)
raise unless Parent164.attribute(:one,:integer)==[Child164]
raise unless Registry164.rescue_from(Exception){nil}==[Exception]
raise unless Registry164.rescue_from("Exception"){nil}==["Exception"]
# Descendant return is discarded by each. Root return is forwarded.
breaker=Module.new{def reload_schema_from_cache(*) = :changed}
Child164.singleton_class.prepend(breaker)
raise unless Parent164.attribute(:two,:integer)==[Child164]
Parent164.singleton_class.prepend(breaker)
raise unless Parent164.attribute(:three,:integer)==:changed
raise unless Registry164.rescue_from(Exception){nil}==[Exception]
puts :ok
