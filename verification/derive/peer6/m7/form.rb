require "active_support/all"
require "rbs"
require "json"
require "digest"
app,sig,fts,out=ARGV
File.readlines("#{__dir__}/form.sha256").each do |line|
  sha,path=line.split
  raise path unless Digest::SHA256.file("#{app}/#{path}").hexdigest==sha
end
leaf=RBS::Parser.parse_signature(File.read("#{sig}/leaf.rbs")).last.select{|d|d.name.to_s=="::Leaf::_Record"}.fetch(0)
m=leaf.members.grep(RBS::AST::Members::MethodDefinition).select{|x|x.name==:leafable}
raise unless Digest::SHA256.file(fts).hexdigest=="07b1f55a3e7e7bf3c82237ca33df68d1d88633571f42999c639efc30158984f5"
raise unless m.one? && m.first.overloads.map{|o|o.method_type.to_s}==["() -> (::Page | ::Section | ::Picture)?"]
calls,(ids,prior)=JSON.load_file(fts)
raise unless ids.sort==[14,15,16,17,62,63]
ids.each{|i|calls.fetch(i)["actual"].first["tags"]=["::String","nil"];prior[i]=true}
forms=%w[Pages Pictures Sections].map do |plural|
  local=(plural+"Controller").remove("Controller").demodulize.singularize.underscore
  dir=plural.downcase
  %w[new edit].each do |a|
    raise unless File.read("#{app}/app/views/#{dir}/#{a}.html.erb").include?(%Q(render "#{dir}/form", book: @book, #{local}: @#{local}))
  end
  i=calls.index{|c|c["methodId"]==24 && c["hosts"]==[{"page"=>19,"picture"=>20,"section"=>23}.fetch(local)]}
  raise unless calls.fetch(i)["actual"]==[{"key"=>"0","tags"=>[]},{"key"=>"id","tags"=>["::String"]}]
  i
end
File.write(out,JSON.generate([calls,[forms,prior]]))
