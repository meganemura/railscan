require "json"
require "digest"
require "prism"
root,base,gem_file,out=ARGV
file="app/models/oauth/client_metadata_document.rb"
path=File.join(root,file)
sha=Digest::SHA256.file(path).hexdigest
raise unless sha=="e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74"
tree=Prism.parse_file(path)
raise unless tree.success?
call=tree.value.breadth_first_search{|n|Prism::CallNode===n && n.name==:each && n.location.start_line==97}
body=call.block.body
ret=body.statements.body.fetch(0)
handler=body.rescue_clause
guard=handler.statements.body.fetch(0)
raise unless Prism::ReturnNode===ret && body.statements.body.one? && !body.ensure_clause && !body.else_clause
raise unless handler.statements.body.one? && !handler.subsequent && Prism::IfNode===guard && !guard.subsequent
eq=guard.predicate
raise unless eq.name==:== && eq.receiver.name==call.block.parameters.parameters.requireds.first.name
last=eq.arguments.arguments.first
raise unless last.name==:last && last.receiver.name==call.receiver.name && guard.statements.body.first.name==:raise
signature=File.read(base+"/oauth/client_metadata_document.rbs")
raise unless signature.match?(/def download_from: .* -> ::String$/)
gem_sha=Digest::SHA256.file(gem_file).hexdigest
missing=ENV.fetch("HOLD","").split(",")
missing<<"producer" unless gem_sha=="3a325c923742c0835e9de2572b73ebb91363a5fdfc9a3934f648f9a453894ca3"
deps=%w[producer nonempty stable each equality return handler wrapper]
unknown=deps & missing
# Normal traversal of a nonempty finite sequence must cross its last iteration.
# Include successful early return, handled exception and unmatched unwind.
edges={prefix:{success:"return",caught_equal:"raise",caught_unequal:"next",other:"unwind"},
 last:{success:"return",caught_equal:"raise",other:"unwind"}}
edges[:last][:caught_unequal]="next" if missing.include?("equality")
fallthrough=!unknown.empty? || edges[:last].value?("next")
File.write(out,JSON.pretty_generate({source:sha,producer:gem_sha,site:[file,call.location.start_line],
 edges:edges,missing:unknown,may_complete_each:fallthrough,normal_result:fallthrough ? nil : "::String",
 requires:{producer:"fixed gem maps to frozen strings or empty array",nonempty:"empty guard raises",
 stable:"sequence remains frozen and local is not rebound",each:"ordinary finite Array traversal",
 equality:"reflexive String equality on the final item",return:"normal body returns nonlocally",
 handler:"matching rescue rethrows on equality, no other normal escape",wrapper:"synchronous yield with no interception or additional exits"},
 verified:false,rename:false}))
