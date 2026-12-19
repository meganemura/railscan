require "fileutils"
# Exercise the production wrapper without performing any file operation.
class Fake248
  include FileUtils
  attr_reader :attempted
  def initialize
    @attempted=[]
  end
  def remove_file(path,force)
    raise unless force
    attempted << path
    :discarded
  end
  def call(paths,**kw)
    rm_f(paths,**kw)
  end
end
obj=Fake248.new
raise unless obj.call([])==[]
raise unless obj.call("a")==["a"]
raise unless obj.call(["b","c"])==["b","c"]
raise unless obj.call(["d"],noop:true).nil?
raise unless obj.attempted==%w[a b c]
puts "empty, string, array, noop paths checked"
