require "prism"
%w[lb wb].each do |id|
 files=Dir[File.join(ENV.fetch("DATA","/workspace/ruby-semantics/tmp"),id,"app/**/*.rb")]
 raise if files.empty?
 c=Hash.new(0)
 files.each do |file|
  ast=Prism.parse_file(file)
  raise file unless ast.success?
  ast.value.breadth_first_search do |n|
   if Prism::CallNode===n
    c[n.name]+=1
    if n.name==:where
     args=n.arguments&.arguments||[]
     c[:spread]+=1 if args.any?{|a| Prism::SplatNode===a || (Prism::KeywordHashNode===a && a.elements.any?{|e|Prism::AssocSplatNode===e})}
    end
   end
   false
  end
 end
 puts [id,files.size,*c.values_at(:scope,:default_scope,:where,:spread,:alias_method,:attr_writer,:attr_accessor,:has_many,:has_and_belongs_to_many)].join("\t")
end
