require_relative "guarded_lookup"
class Record
  attr_accessor :mark
  def self.preload(*) = self
  def self.find_by(id:) = id
  def self.find(id) = id
end
class Viewer
  def admin? = true
end
source=<<~RUBY
  def lookup(hit, id)
    record = Record.preload(:a).find_by(id: hit)
    record ||= Record.preload(:a).find(id) if @viewer&.admin?
    if @viewer && record
      record.mark = 1
    end
    record
  end
RUBY
check=->(s){ guarded_lookup(Prism.parse(s).value.statements.body.first,["Record"]) }
raise unless check.call(source).first=="::Record?"
[source.sub("@viewer &&","@other &&"),source.sub("record.mark = 1","record.size"),
 source.sub("record.mark = 1","return record"),source.sub("&&","||")].each { raise if check.call(_1) }
klass=Class.new { attr_accessor :viewer }
klass.class_eval(source)
obj=klass.new
r=Record.new
raise unless obj.lookup(nil,[])==nil && obj.lookup(r,[])==r
obj.viewer=Viewer.new
raise unless obj.lookup(nil,r)==r && r.mark==1
begin
  obj.lookup(nil,[])
  raise
rescue NoMethodError => e
  raise unless e.name==:mark=
end
# An effect on the second guard invalidates the exclusion.
klass.class_eval(source.sub("find(id)", "find((@viewer = nil; id))"))
raise unless obj.lookup(nil,[])==[]
raise if check.call(source.sub("find(id)", "find((@viewer = nil; id))"))

require_relative "error_guard"
guard=<<~RUBY
  def action
    problem = if !(obj = lookup)
      "absent"
    elsif obj.invalid?
      "bad"
    end
    if problem
      report
      return
    end
    obj.mark
  end
RUBY
witness=->(s){ implied_guard(Prism.parse(s).value.statements.body.first) }
raise unless witness.call(guard)
[guard.sub('"absent"','nil'),guard.sub("return","nil"),guard.sub("obj.mark","obj = nil; obj.mark"),
 guard.sub('"bad"',"obj = nil"),guard.sub("if problem","if other")].each { raise if witness.call(_1) }
