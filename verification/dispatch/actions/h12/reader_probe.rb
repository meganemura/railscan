require "digest"
require "active_support"
require "active_support/core_ext/object/blank"
path=ARGV.fetch(0)
raise unless Digest::SHA256.file(path).hexdigest=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
load File.expand_path(path)
raise unless Search.allocate.what.nil?
a=Search.new({results_count:0},nil)
raise unless [a.what,a.order,a.page]==[:comments,:newest,1]
b=Search.new({what:"stories",order:"score",page:"2"},nil)
raise unless [b.what,b.order,b.page]==[:stories,:score,2]
class ChangingKeys
  def [](key)
    return unless key==:what
    @count=(@count||0)+1
    @count==1 ? "stories" : "other"
  end
end
raise unless Search.new(ChangingKeys.new,nil).what==:other
class EarlyRead < Search
  attr_reader :prior
  def initialize(*)
    @prior=what
    super
  end
end
c=EarlyRead.new({},nil)
raise unless c.prior.nil? && c.what==:comments
p [a.what,b.what,c.prior,c.what]
