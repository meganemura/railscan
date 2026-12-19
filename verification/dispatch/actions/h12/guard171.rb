require "prism"
require "json"
require "digest"

def guarded(node)
  return unless Prism::IfNode===node && !node.subsequent && Prism::ReturnNode===node.statements&.body&.last
  test=node.predicate
  # Match the full predicate. An extra || permit_admin could bypass the check.
  match=/\A!\(\((@\w+) = (\w+)\) && (\1\.\w+\?\(@\w+\))\)\z/.match(test.slice) ||
        /\A!\((@\w+) = (\w+)\) \|\| (\1\.\w+\?)\z/.match(test.slice)
  return unless match
  [match[1],match[2],test.location.end_offset-match[3].bytesize-(test.slice.end_with?(")") ? 1 : 0)]
end

return unless __FILE__==$PROGRAM_NAME
root=ARGV.fetch(0)
file="app/controllers/comments_controller.rb"
src=File.read("#{root}/#{file}")
digest=Digest::SHA256.hexdigest(src)
raise unless digest=="5fe2545fd3b8f3ab837f7f2b9c1a91348b1f992dffd014fdb8865fff567955dd"
sig=File.read("#{root}/sig/sigfactory/comments_controller.rbs")
raise unless sig.include?("private def find_comment: () ?{ (?) -> untyped } -> (::Comment | nil)")
base=File.read(ENV.fetch("CHAIN_INPUT","tmp/pre171.tsv"))
taken=base.split("\0").find{|r|r.lines.first.chomp==file}&.split("\n\n")&.first.to_s.lines.drop(1).map(&:to_i)
rows=[]
proof=[]
held=ENV.fetch("HOLD","").split(",")
tree=Prism.parse(src)
raise if tree.failure?
tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
  klass.body.body.grep(Prism::DefNode).each do |meth|
    next unless Prism::StatementsNode===meth.body
    guard,*tail=meth.body.body
    var,finder,start=guarded(guard)
    next unless finder=="find_comment"
    deps=%w[closed_lookup normal_comment_or_nil stable_user standard_not]
    add=lambda do |offset,needs|
      next if taken.include?(offset)
      raise unless src.byteslice(offset,var.bytesize)==var
      active=!needs.intersect?(held)
      proof<<{method:meth.name,guard:guard.predicate.slice,offset:,var:,finder:,needs:,active:}
      rows<<"#{offset}\t#{var}\t::Comment" if active
    end
    add.call(start,deps)
    tail.each do |stmt|
      break if stmt.slice.match?(/#{var}\s*=(?!=)/)
      stack=[stmt]
      while n=stack.pop
        next if Prism::BlockNode===n || Prism::LambdaNode===n || Prism::DefNode===n
        stack.concat(n.compact_child_nodes)
        next unless Prism::CallNode===n && Prism::InstanceVariableReadNode===n.receiver && n.receiver.slice==var
        add.call(n.receiver.location.start_offset,deps+%w[stable_ivar no_retry_or_redo])
      end
    end
  end
end
File.write("#{root}/guard171-proof.json",JSON.pretty_generate({file:,digest:,sig:Digest::SHA256.hexdigest(sig),proof:}))
File.write("#{root}/guard171.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre171.tsv",base)
ARGV.replace([root,"pre171","guard171"])
load File.join(__dir__,"merge_sites.rb")
