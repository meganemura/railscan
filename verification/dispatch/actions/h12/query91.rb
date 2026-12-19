require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
rules = {
 "core/class_methods"=>{"arel_table"=>"::Arel::Table"},
 "query_methods"=>{"arel"=>"::Arel::SelectManager"},
 "relation"=>{"delete_all"=>"::Integer","arel_table"=>"::Arel::Table"},
 "spawn_methods"=>{}
}
ledger = []
rules.each do |file,methods|
  path = "sig/sigfactory/active_record/#{file}.rbs"
  text = File.read("tmp/pre-query91/#{path}")
  pin = Digest::SHA256.hexdigest(text)
  methods.each do |name,type|
    deps = ["standard_relation",name]
    ok = !held.intersect?(deps)
    ledger << {file:,pin:,name:,type:,deps:,ok:}
    next unless ok
    text.sub!(/(def #{name}: .* -> )untyped$/) { $1+type } or raise name
  end
  if file=="query_methods"
    text << "\nclass ::Arel::SelectManager\n"
    deps = ["ordinary_arel","manager_as"]
    result = held.intersect?(deps) ? "untyped" : "::Arel::Nodes::TableAlias"
    ledger << {file:,pin:,deps:,result:}
    text << "  def as: (untyped) -> #{result}\n" unless held.include?("absent_manager_as")
    deps = ["ordinary_arel","manager_exists"]
    result = held.intersect?(deps) ? "untyped" : "::Arel::Nodes::Exists"
    ledger << {file:,pin:,deps:,result:}
    text << "  def exists: () -> #{result}\n" unless held.include?("absent_manager_exists")
    text << "end\nclass ::Arel::Nodes::TableAlias < ::Arel::Nodes::Node\nend\nclass ::Arel::Nodes::As < ::Arel::Nodes::Node\nend\nclass ::Arel::Nodes::Exists < ::Arel::Nodes::Node\n"
    deps = ["ordinary_arel","exists_as"]
    result = held.intersect?(deps) ? "untyped" : "::Arel::Nodes::As"
    ledger << {file:,pin:,deps:,result:}
    text << "  def as: (untyped) -> #{result}\n" unless held.include?("absent_exists_as")
    text << "end\n"
  end
  if file=="spawn_methods"
    deps = %w[standard_relation relation_merge]
    ledger << {file:,pin:,deps:,ok:!held.intersect?(deps),argument:"ActiveRecord::Relation",result:"self"}
  end
  if file=="spawn_methods" && !held.intersect?(deps)
    text.sub!("def merge!: (untyped other", "def merge!: (::ActiveRecord::Relation other) -> self\n            | (untyped other") or raise
  end
  File.write("#{root}/#{path}",text)
end
File.write("#{root}/query91-proof.json",JSON.pretty_generate({held:,ledger:}))
