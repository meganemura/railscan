require "json"
require "digest"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
source=Digest::SHA256.file("#{root}/app/helpers/application_helper.rb").hexdigest
raise unless source=="fe1e8010470fe0417487bcf12b3d24187d8f7fec2b9e086a915f8eb6334e32fb"
proof={}
%w[object numeric application_helper].each do |name|
  base=File.read("tmp/pre160/#{name}.rbs")
  body=base.dup
  apply=lambda do |method,args,result,deps|
    pattern=/^(  def #{Regexp.escape(method)}: )(.*)( -> )(.*)$/
    raise unless base.scan(pattern).size==1
    active=!held.intersect?(deps)
    proof["#{name}##{method}"]={source:,deps:,active:,result:,args:,base:Digest::SHA256.hexdigest(base)}
    body.sub!(pattern){$1+(args||$2)+$3+result} if active
  end
  if name=="application_helper"
    apply.call("page_count","(::Integer record_count, ::Integer entries_per_page) ?{ (?) -> untyped }","::Integer",%w[paging integer_arithmetic count_inputs])
    apply.call("page_numbers_for_pagination","(::Integer max, ::Integer cur) ?{ (?) -> untyped }","::Array[::Integer | ::String]",%w[paging integer_arithmetic page_inputs core_range_array max_pages_15])
  else
    %w[blank? present?].each{|m|apply.call(m,nil,"bool",["rails_predicates",name,"boolean_empty_overrides"])}
  end
  File.write("#{root}/sig/sigfactory/#{name}.rbs",body)
end
File.write("#{root}/predicate160.json",JSON.pretty_generate(proof))
