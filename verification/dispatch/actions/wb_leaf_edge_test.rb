require "active_support/inflector"
def assign(host,found)
  @leaf=found
  variable=host.delete_suffix("Controller").demodulize.singularize.underscore
  instance_variable_set("@"+variable,:associated)
  @leaf
end
%w[Pages Pictures Sections].each{|h|raise unless assign(h+"Controller",:record)==:record}
raise unless assign("LeafController",:record)==:associated
raise unless assign("PagesController",[:record]).is_a?(Array)
puts "three standard hosts, collision and collection controls ok"
