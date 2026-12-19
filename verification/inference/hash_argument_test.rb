require_relative "hash_argument"
def infer(expr,assets={a:{string:true}})
  node = Prism.parse("obj.consume(item, #{expr})").value.statements.body.first
  HashArgument.analyze(node,"title","attributes",assets)
end
raise unless infer("attributes")==:merged
raise unless infer('title: "ok"')==:literal
raise unless infer('title: row["title"]'.sub('row','it_local')).nil?
raise if infer('title: nil')
raise if infer('title: "s", other: 0')
raise if infer('**opts')
node = Prism.parse('row = src; obj.consume(item, title: row["title"])').value.statements.body.last
raise unless HashArgument.analyze(node,"title","attributes",{a:{string:true}})==:asset
raise if HashArgument.analyze(node,"title","attributes",{a:{string:false}})
raise if HashArgument.analyze(node,"title","attributes",{})
puts "hash input tests OK"
