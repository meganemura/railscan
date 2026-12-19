require "tmpdir"
require "fileutils"
require_relative "wb_view_sites"
Dir.mktmpdir do |root|
  path=root+"/app/views"
  FileUtils.mkdir_p(path)
  text="例 <%= tally(row) %> / <%= tally(other) %>\n<% if tally(row) %>\n"
  File.write(path+"/a.html.erb",text)
  File.write(path+"/x.json.jbuilder","json.tally row.tally")
  sends,explicit,unknown=ViewSites.scan(root,["tally"])
  offsets=sends.fetch("tally").map { _1[2] }
  raise unless offsets.uniq.size==2 && offsets.all? { text.byteslice(_1,5)=="tally" }
  raise unless explicit.size==2 && explicit.map { _1.last[2] }.uniq.size==2
  raise unless unknown.one? && unknown.first[1]==2 && unknown.first.last==["tally"]
end
puts "ok"
