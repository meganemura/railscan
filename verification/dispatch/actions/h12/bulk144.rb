require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
results = %w[insert insert! insert_all insert_all! upsert upsert_all]
facts = []
{"querying"=>"tmp/pre-bulk144.rbs","relation"=>"tmp/pre-bulk144-rel.rbs"}.each do |owner,path|
  text = File.read(path)
  (results+%w[delete_all update_all]).each do |name|
    deps = ["standard_relation",name]
    deps << "standard_delegation" if owner=="querying"
    type = results.include?(name) ? "::ActiveRecord::Result" : "::Integer"
    ok = !held.intersect?(deps)
    facts << {owner:,name:,deps:,type:,ok:}
    text.sub!(/(  def #{name}: .* -> )untyped$/) { $1+type } if ok
  end
  File.write("#{root}/sig/sigfactory/active_record/#{owner}.rbs",text)
end
File.write("#{root}/bulk144-proof.json",JSON.pretty_generate({facts:,held:}))
