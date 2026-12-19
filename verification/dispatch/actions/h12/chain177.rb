# Replay in a disposable copy of left158 with the frozen page162 call inventory.
require "digest"
require "json"
require "rbconfig"
root=ARGV.fetch(0)
raise if ENV.key?("CHAIN_INPUT")
steps=[]
%w[dsl163 expect165 entry168 guard171 hat172 allowed174].each do |script|
  system(RbConfig.ruby,File.join(__dir__,"#{script}.rb"),root,exception:true,out:File::NULL)
  ENV["CHAIN_INPUT"]="#{root}/merged.tsv"
  steps<<[script,Digest::SHA256.file(ENV.fetch("CHAIN_INPUT")).hexdigest]
end
inputs=Dir["#{root}/{app,sig}/**/*.{rbs,rb}"].sort.to_h do |path|
  [path.delete_prefix("#{root}/"),Digest::SHA256.file(path).hexdigest]
end
File.write("#{root}/chain177.json",JSON.pretty_generate({steps:,inputs:,held:ENV.fetch("HOLD","").split(",")}))
