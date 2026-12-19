require "json"
require "digest"
require "rbs"
require "fileutils"
root,full,index,out=ARGV
raise if File.exist?(out)
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
rows=ledger["rows"].select { _1["name"]=="leafable_name" }
ids=["ActiveModel::Name#singular","String#inquiry","memo exclusive","stable dispatch"]
expected=%w[Page Picture Section]
[true,false].each do |single|
  slice=rows.select { _1["single"]==single }
  raise unless slice.map { _1["host"] }.sort==expected
  slice.each do |r|
    src=File.read("#{root}/#{r["source"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["ids"][1] && r["hold"].empty?
    body=src.lines[r["line"]].strip
    if single
      raise unless body=="@leafable_name ||= ActiveModel::Name.new(self).singular.inquiry"
      raise unless r["observed"]=={"owner"=>"Leafable::ClassMethods","singleton"=>false}
    else
      raise unless body=="self.class.leafable_name"
      edge=r["edges"].find { _1["site"].last=="leafable_name" }
      raise unless edge["hold"].empty? && edge["candidates"]==["Leafable::ClassMethods"]
    end
    ids.concat(r["ids"])
    ids << r["host"]+":include"
  end
end
changes=[]
FileUtils.cp_r(full+"/sig/sigfactory",out)
%w[leafable/class_methods leafable].each do |file|
  deps=ids.uniq
  deps+=["self.class","all hosts"] if file=="leafable"
  next if deps.include?(ENV["REVOKE"])
  path=out+"/"+file+".rbs"
  src=File.read(path)
  raise unless src.sub!(/^(  def leafable_name: .* -> )untyped$/) { $1+"::String" }
  RBS::Parser.parse_signature(src)
  File.write(path,src)
  changes << {file:,deps:,to:"::String"}
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],rows:,changes:,verified:false,rename:false,
 assumptions:ledger["assumes"]+["ordinary ActiveModel::Name; inquiry returns String subtype; no other memo writers; no further hosts or subclasses overriding class dispatch"]}))
p changes.map { _1[:file] }
