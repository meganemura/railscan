require "sigfactory"
require "json"
paths=Dir["#{ARGV.fetch(0)}/app/**/*.rb"].sort
groups={"LB"=>paths}
%w[parser csv rbs].each do |gem|
  groups[gem]=Dir["#{Gem::Specification.find_by_name(gem).full_gem_path}/lib/**/*.rb"].sort
end
out={}
groups.each do |group,files|
  total=0
  candidates=[]
  failures=[]
  files.each do |file|
    text=File.read(file)
    tree=Prism.parse(text)
    unless tree.success?
      failures<<file
      next
    end
    tree.value.breadth_first_search{|n|total+=1 if Prism::DefNode===n;false}
    Sigfactory::Reassigned.replacements(text).each{|line,type|candidates<<[file,line,type]}
  end
  out[group]={files:files.size,failures:,defs:total,candidates:}
  p [group,files.size,failures.size,total,candidates.size]
end
File.write(ARGV.fetch(1),JSON.generate(out))
