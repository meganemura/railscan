require_relative "forward_catalog"
app,rbs=ARGV
page=pin(rbs,"bfeadf5ec61f4a3844228b20043979b64c9ac801cff5c0c1385e6cb1148ab3f2")
decls=RBS::Parser.parse_signature(page).last
def signature(out,ds,owner,method,expected,visibility=nil)
  members=ds.select{|d|d.name.to_s==owner}.flat_map(&:members)
  rows=members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:instance && m.name==method}
  return false unless rows.one?
  m=rows.first
  return false unless m.overloads.one?
  out << m.overloads.first.method_type.to_s
  m.visibility==visibility && !m.overloading? && m.overloads.map{|o|o.method_type.to_s}==[RBS::Parser.parse_method_type(expected).to_s]
end
def match_page(ds,model,controller,out=[])
  base="_#{model}Page"
  arg=model=="Topic" ? "::User?" : ""
  specs=[["Scope",:limit,"(::Integer) -> ::#{base}Limited"],
         ["Limited",:offset,"(::Integer) -> ::#{base}Offset"],
         ["Offset",:for_presentation,"(#{arg}) -> ::#{base}Presented"],
         ["Presented",:hydrate,"(::User?) -> ::#{base}Hydrated"],
         ["Hydrated",:to_a,"() -> ::Array[::#{model}]"]]
  specs.all?{|suffix,m,t| signature(out,ds,base+suffix,m,t)} &&
    signature(out,ds,"::#{controller}Controller",:paginate,"(::#{base}Scope) -> [::Array[::#{model}], bool]",:private)
end
extracted=[]
{"Story"=>["Stories","cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"],
 "Topic"=>["Topics","606d9130a1b69fc4c84a714c3f2b33241899c8a9efe2c9615a85a18bd1cc50ef"]}.each do |model,(owner,sha)|
  var=owner.downcase
  src=pin("#{app}/app/controllers/#{var}_controller.rb",sha)
  arg=model=="Topic" ? "(@user)" : ""
  raise unless src.include?("def paginate(scope)\n    #{var} = scope.limit(Story::PER_PAGE + 1).offset((page - 1) * Story::PER_PAGE).for_presentation#{arg}.hydrate(@user).to_a\n    [#{var}.first(Story::PER_PAGE), #{var}.size > Story::PER_PAGE]\n  end")
  raise unless match_page(decls,model,owner,extracted)
  dependencies=decls.select{|d|d.name.to_s.start_with?("_#{model}Page")}
  raise unless dependencies.size==5
  dependencies.each { |dep| raise if match_page(decls-[dep],model,owner) }
  puts "#{model}: 5 edges and tuple matched"
end
raise unless system("lean","--run","#{__dir__}/PageTransfer.lean",*extracted)
