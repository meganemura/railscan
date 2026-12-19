require_relative "verification/inference/permit_boot"
class BootModel
 attr_accessor :field
end
class BootController
 def params = nil
 def helper = nil
end
autoload :DeferredModel, "never_load_this"
raise unless PermitBoot.loaded("DeferredModel").nil? && Object.autoload?(:DeferredModel)
x=PermitBoot.capture("BootModel","BootController","helper",["field"],__FILE__)
raise unless x[:status]=="open" && x[:targets].size==8 && x[:targets]["BootModel#field"]
p x[:status]
