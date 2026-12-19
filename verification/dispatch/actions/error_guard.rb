require "prism"
require "json"
require "digest"
# Research witness only. Never filter diagnostics or rewrite the application.
def implied_guard(fn)
  return unless Prism::StatementsNode === fn.body
  error,exit_path,*rest=fn.body.body
  return unless Prism::LocalVariableWriteNode === error && Prism::IfNode === error.value
  branch=error.value
  neg=branch.predicate
  return unless Prism::CallNode === neg && neg.name==:! && !neg.arguments && !neg.block && !neg.safe_navigation? &&
    Prism::ParenthesesNode === neg.receiver && neg.receiver.body.body.one?
  assignment=neg.receiver.body.body.first
  return unless Prism::LocalVariableWriteNode === assignment && assignment.name!=error.name &&
    Prism::CallNode === assignment.value && !assignment.value.receiver && !assignment.value.arguments && !assignment.value.block
  return unless branch.statements.body.one? && Prism::StringNode === branch.statements.body.first
  return unless Prism::IfNode === exit_path && !exit_path.subsequent && exit_path.predicate.slice==error.name.to_s &&
    Prism::ReturnNode === exit_path.statements.body.last
  # No later alias of the local slot through a block parameter or assignment.
  rest.unshift(branch.subsequent) if branch.subsequent
  return if rest.any? { |n| n.breadth_first_search { |x| x.respond_to?(:name) && x.name==assignment.name && ![Prism::LocalVariableReadNode,Prism::CallNode].any? { _1===x } } }
  {method:fn.name,callee:assignment.value.name,local:assignment.name,on_false:branch.statements.slice,
   flag:error.name,exit_line:exit_path.statements.body.last.location.start_line,after:exit_path.location.end_offset,
   assumes:["standard !", "no hidden local writes, binding or nonlocal jumps"],conclusion:"truthy on continuation"}
end

if $PROGRAM_NAME==__FILE__
  path,ledger=ARGV
  src=File.binread(path)
  target=JSON.parse(File.read(ledger))["added"].first
  tree=Prism.parse(src).value
  rows=[]
  tree.breadth_first_search do |n|
    if Prism::DefNode === n && (row=implied_guard(n)) && row[:callee].to_s==target["name"]
      rows<<row
    end
    false
  end
  puts JSON.pretty_generate({source:Digest::SHA256.hexdigest(src),lookup:target,rows:,verified:false})
end
