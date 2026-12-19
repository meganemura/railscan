require "json"
require "digest"
require "open3"
root,path = ARGV
raise unless Digest::SHA256.file(path).hexdigest=="1c250bb455d922aed3c329563d91b7a5e26e880bd75b3eed866d9386fd27c347"
_,(rows,reads) = JSON.load_file(path)
raise unless rows.size==1501 && reads.first.size==1501
%w[checked alias missing].each do |name|
  origins,(pool,_) = JSON.load_file("#{root}/#{name}.origin")
  file = "#{root}/#{name}.read"
  File.write(file,JSON.generate([origins,[pool,[rows,reads.first]]]))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/OriginRead.lean",file)
  raise log[0,350] unless ok.success? && JSON.parse(log.lines.last)==(name=="checked")
  puts log
end
