require "active_support"
require "active_support/core_ext/module/delegation"
class Wrapper
  attr_accessor :target
  delegate :title, to: :target
end
def raises(error)
  yield
  raise "unexpected normal exit"
rescue error
end
wrapper=Wrapper.new
raises(ActiveSupport::DelegationError) { wrapper.title }
target=Struct.new(:title)
[nil,"title"].each do |value|
  wrapper.target=target.new(value)
  raise unless wrapper.title==value
  raises(ArgumentError) { wrapper.title(1) }
  raises(ArgumentError) { wrapper.title(key: 1) }
end
wrapper.singleton_class.prepend(Module.new { def title = 1 })
raise unless wrapper.title==1
base,full,held,one=ARGV
%w[page section picture leafable].each do |file|
  read=->(path){File.read(path+"/"+file+".rbs")}
  raise unless read[base]==read[held] && read[base]!=read[full]
  raise unless read[one]==read[file=="page" ? base : full]
  raise unless read[full].scan(/\*untyped/).size==read[base].scan(/\*untyped/).size
end
