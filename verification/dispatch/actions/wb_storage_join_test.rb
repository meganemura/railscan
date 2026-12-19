require "active_support"
require "active_support/core_ext/module/attribute_accessors"
class Live; end
class Double; end
class Host
  mattr_accessor :backend, default: Live
end
class Child < Host; end
reader=Child.new
fake=Double.new
[Live,fake].repeated_permutation(3) do |seq|
  seq.each_with_index do |value,i|
    target=i.even? ? Host : reader
    raise unless target.public_send(:backend=,value).equal?(value)
    raise unless Host.backend.equal?(value) && reader.backend.equal?(value)
  end
end
Host.backend=Live
reader.backend=nil
raise unless Host.backend.nil?
base,full,*withdrawals=ARGV
read=->(dir){File.read(dir+"/oauth/client_metadata_document.rbs")}
raise unless read[full].scan("singleton(::Net::HTTP)").size==4
raise unless withdrawals.size==5 && withdrawals.all? { read[_1]==read[base] }
