require "steep"
require "sigfactory/workspace"
include Sigfactory
FactsView=Data.define(:namespaces,:expansions,:views)
%w[lb wb].each do |id|
 root=File.expand_path("data/#{id}")
 paths=Dir.chdir(root){Dir["{app,lib,test,spec}/**/*.rb"]}
 raise if paths.empty?
 workspace=Workspace.new(root)
 off,on=["0","1"].map do |flag|
  ENV["SIGFACTORY_TEST_SELF"]=flag
  workspace.send(:written_variables,paths,FactsView.new([],{},[]))
 end
 p [id,off.size,on.size,(off.keys-on.keys).size,(on.keys-off.keys).size]
end
