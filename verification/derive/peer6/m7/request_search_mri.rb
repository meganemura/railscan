require "action_controller"
require "active_support/all"
require "digest"
class Leaf; end
file=File.join(ARGV.fetch(0),"app/models/leaf/searchable.rb")
raise unless Digest::SHA256.file(file).hexdigest=="c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47"
load file
probe=Class.new.extend(Leaf::Searchable::ClassMethods)
queries=[nil,"", "apple", "OR AND NOT", false,true,13,1.5,ActionController::Parameters.new(q:"abc"),
         ["foo",1,[nil,"bar"]],[]]
outputs=queries.map{|q|probe.sanitize_query_syntax(q)}
raise unless outputs.all?{|s|s.nil? || String===s} && outputs[2]=='"apple"'
# Failure of the to_s premise outside the closed input family.
other=Object.new
def other.to_s = 1
begin
  probe.sanitize_query_syntax(other)
  raise
rescue NoMethodError => e
  raise unless e.name==:scrub
end
p [queries.size,outputs.count(nil),:bad_conversion_raised]
