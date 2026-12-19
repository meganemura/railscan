require "prism"
require "set"
require "sigfactory/assigned"
root=ENV.fetch("DATA","/workspace/ruby-semantics/tmp")
%w[lb wb].each do |app|
 paths=Dir["#{root}/#{app}/app/**/*.rb"]
 files=paths.to_h { [_1,File.read(_1)] }
 found=Hash.new(0)
 files.each_value do |s|
  ast=Prism.parse(s)
  raise unless ast.success?
  ast.value.breadth_first_search do |node|
    if Prism::CallNode===node
      found[:allocate]+=1 if node.name==:allocate
      if %i[define_method alias_method attr attr_reader attr_accessor].include?(node.name)
        node.arguments&.arguments&.each do |a|
          found[:literal_halt]+=1 if a.respond_to?(:unescaped) && %w[raise fail head redirect_to render redirect_back].include?(a.unescaped)
        end
      end
    end
    false
  end
 end
 vars=Sigfactory::Assigned.variables(files,[],plain:true)
 puts [app,paths.size,found[:allocate],found[:literal_halt],vars.size,vars.count(&:settled?)].join("\t")
end
