require "action_controller"
require "tempfile"
Tempfile.create do |file|
  upload=ActionDispatch::Http::UploadedFile.new(tempfile:file,filename:"sample")
  [upload,nil,false,1,"s",["s"],{k:1}].each do |v|
    params=ActionController::Parameters.new(value:v)
    raw=params[:value]
    filtered=params.permit(:value)
    seen=[]
    filtered.reject { |_,value| seen << value; false }
    expected=Array===v || Hash===v ? [] : [raw]
    raise unless seen==expected
  end
end
base,full,none,raw,filtered,permit=ARGV
%w[uploaded_files first_run].each do |file|
  read=->(dir){File.read(dir+"/"+file+".rbs")}
  raise unless read[base]==read[none] && read[base]!=read[full]
  [raw,filtered].each { |dir| raise unless read[dir]==read[file=="uploaded_files" ? base : full] }
  raise unless read[permit]==read[file=="first_run" ? base : full]
end
