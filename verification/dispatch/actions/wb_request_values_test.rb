require "action_controller"
require "tempfile"
def admitted?(x)
  case x
  when Array then x.all? { admitted?(_1) }
  when nil,true,false,String,Integer,Float,ActionController::Parameters,ActionDispatch::Http::UploadedFile then true
  else false
  end
end
Tempfile.create do |f|
  upload=ActionDispatch::Http::UploadedFile.new(tempfile:f,filename:"sample")
  [nil,false,true,"x",1,2.0,upload,{a:1},[[{a:false}]]].each do |v|
    request=ActionController::Parameters.new(entry:{value:v})
    raise unless admitted?(request.fetch(:entry,{})[:value])
  end
end
raise if admitted?(ActionController::Parameters.new(key:Object.new)[:key])
raise unless ActionController::Parameters.new.fetch(:entry,{})[:value].nil?
base,full,held,search,view,default=ARGV
files=%w[sections_controller leaf/searchable/class_methods leaf/searchable searches_helper forms_helper]
read=->(dir){files.flat_map { |file| File.readlines(dir+"/"+file+".rbs").grep(/def /) }}
raise unless read[base]==read[held]
raise unless [full,search,view,default].map { |dir| (read[dir]-read[base]).length }==[5,3,2,4]
