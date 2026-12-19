require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
rules = {
  "table"=>["`[]`","::Arel::Attributes::Attribute"],
  "insert_manager"=>["insert","::Arel::InsertManager?"],
  "update_manager"=>["set","::Arel::UpdateManager"],
  "predications"=>["eq","::Arel::Nodes::Equality"],
  "tree_manager/statement_methods"=>["where","self"]
}
facts = rules.map do |file,(name,type)|
  text = File.read("tmp/pre-arel84/#{File.basename(file)}.rbs")
  pin = Digest::SHA256.hexdigest(text)
  deps = ["ordinary_arel",file]
  ok = !held.intersect?(deps)
  if ok
    text.sub!(/(def #{Regexp.escape(name)}: .* -> )untyped$/) { $1 + type } or raise name
    text << "\nclass ::Arel::Nodes::Equality\nend\n" if name == "eq"
  end
  File.write("#{root}/sig/sigfactory/arel/#{file}.rbs",text)
  {file:,pin:,deps:,name:,type:,ok:}
end
File.write("#{root}/arel84-proof.json",JSON.pretty_generate(facts))
