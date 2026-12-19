require "active_support"
require "active_support/core_ext/module/attribute_accessors"
class ParentFixture
  mattr_accessor :value, default: "start"
end
class ChildFixture < ParentFixture
end
instance=ChildFixture.new
[false,nil,Object.new,"text"].each do |v|
  [ParentFixture,instance].each do |writer|
    raise unless writer.public_send(:value=,v).equal?(v)
    raise unless ParentFixture.value.equal?(v) && instance.value.equal?(v)
  end
end
# Assignment syntax alone does not establish the method result.
instance.singleton_class.prepend(Module.new { def value=(v); :other; end })
raise unless (instance.value="x")=="x" && instance.public_send(:value=,"x")==:other
raise unless ParentFixture.value=="text"
base,full,held,*groups=ARGV
files=%w[page action_text/markdown oauth/client_metadata_document]
read=->(dir){files.flat_map { |file| File.readlines(dir+"/"+file+".rbs") }}
raise unless read[base]==read[held]
raise unless [full,*groups].map { (read[_1]-read[base]).size }==[5,3,4,3]
