require "prism"
require "active_record"
require "digest"
source=ARGV.fetch(0)
raise unless Digest::SHA256.file(source).hexdigest=="0c2fe8b153ff330d554caf26a0240c8e57e2fc6172a3c13a5e23a630dcc32ae0"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:docs) do |t|
  t.json :terms,null:false
  t.json :matched_terms,null:false
  t.integer :token_count
  t.float :logit
end
class Doc < ActiveRecord::Base; end
tree=Prism.parse_file(source).value
%i[recalculate row].each do |name|
  Doc.class_eval(tree.breadth_first_search{|n|Prism::DefNode===n && n.name==name}.slice)
end
doc=Doc.new(terms:["x"],token_count:4)
raise unless doc.matched_terms.nil?
raise unless doc.recalculate("x"=>2.0).equal?(doc) && doc.row["matched_terms"]=={"x"=>1.0}
doc.save!
raise unless doc.reload.matched_terms=={"x"=>1.0}
doc.row["terms"]<<1
raise unless doc.terms.last==1
empty=Doc.new(terms:[],token_count:0).recalculate({})
raise unless empty.matched_terms=={} && empty.logit==0.0
broken=Doc.new(terms:["x"],token_count:0)
begin
  broken.recalculate("x"=>1.0)
  raise "expected failure"
rescue TypeError
  raise unless broken.matched_terms=={"x"=>nil}
end
