require "json"
require "fileutils"
require "rbs"
require "digest"
prior,out=ARGV
raise if File.exist?(out)
source=JSON.parse(File.read(prior+".json"))
rows=source["changes"].select { _1["generated"] }
raise unless rows.size==3 && source["hosts"].map { _1["host"] }==["Leaf"]
ids=rows.flat_map { _1["ids"] }.uniq+["Positionable self","count without grouping"]
FileUtils.cp_r(prior,out)
unless ids.include?(ENV["REVOKE"])
  path=out+"/positionable.rbs"
  text=File.read(path)
  raise unless text.sub!("module ::Positionable : ::ApplicationRecord, ::Leaf::_Record","module ::Positionable : ::ApplicationRecord, ::Leaf::_Record, ::Positionable::_Host")
  text << "\ninterface ::Positionable::_Ungrouped\n  def count: () -> ::Integer\n  def minimum: (:position_score) -> ::Float?\n  def maximum: (:position_score) -> ::Float?\nend\n\ninterface ::Positionable::_Host\n"
  rows.each do |row|
    type=row.fetch("type")
    type="(#{type} & ::Positionable::_Ungrouped)" if row["name"]=="all_positioned_siblings"
    text << "  def #{row["name"]}: () -> #{type}\n"
  end
  text << "end\n"
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write(out+".json",JSON.pretty_generate({boot:source["boot"],ids:,verified:false,rename:false,source:Digest::SHA256.file(prior+".json").hexdigest,
  assumes:source["assumes"]+["implicit self only on the captured host; zero argument count without grouping, no block"]}))
