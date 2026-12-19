require "prism"
require "json"
require "digest"
require "rbs"
root,out=ARGV
held=ENV.fetch("HOLD","").split(",")
target=:determine_constant_from_test_name
owners=[]
uses=[]
Dir["#{root}/*/lib/**/*.rb"].sort.each do |path|
  src=File.read(path,encoding:"ASCII-8BIT")
  next unless src.include?(target.to_s)
  tree=Prism.parse(src)
  raise path unless tree.success?
  pin=Digest::SHA256.hexdigest(src)
  tree.value.breadth_first_search do |n|
    if Prism::DefNode===n && n.body
      meta={path:path.delete_prefix(root+"/"),pin:,method:n.name,line:n.location.start_line}
      if n.name==target
        owners<<meta.merge(source:n.slice)
      else
        n.body.breadth_first_search do |call|
          if Prism::CallNode===call && call.name==target
            uses<<[meta,n,call]
          end
          false
        end
      end
    end
    false
  end
end
raise [owners.size,uses.size].inspect unless owners.size==2 && uses.size==5
raise unless owners.map{|o|Digest::SHA256.hexdigest(o[:source])}.sort==%w[0e1fcc877f8559fbfdea89997c2cbde4bcf8431424737d930dbbdd9ef3815b20 2a84fde0334036ff92dca24692b7e12e4fd0c3785ae088d16c774fd3049c78c5]
rows=uses.map do |meta,n,call|
  b=call.block
  raise unless !call.receiver && call.arguments.slice=="name" && b.parameters.slice=="|constant|"
  guard=b.body.slice
  tag=case guard
  when /\AClass === constant && constant < [A-Z]\w*(?:::[A-Z]\w*)*\z/ then "::Class"
  when "Module === constant && !(Class === constant)" then "::Module"
  else raise guard
  end
  stmts=n.body.body
  nonnil=false
  if stmts.size==3
    lhs,check,tail=stmts
    raise unless Prism::LocalVariableWriteNode===lhs && lhs.value.equal?(call) && tail.slice==lhs.name.to_s
    raise unless check.slice.match?(/\Araise \w+\.new\(name\) if #{lhs.name}\.nil\?\z/)
    nonnil=true
  else
    raise unless stmts.one? && stmts.first.equal?(call)
  end
  needs=%w[standard_classifier stable_dispatch closed_owner_set yield_identity no_nonlocal_exit]
  needs<<"ordinary_nil_raise" if nonnil
  needs<<"stable_repeated_read" if tag=="::Module"
  needs<<"only_same_value_owners" if tag=="::Class"
  type=tag+(nonnil ? "" : "?")
  RBS::Parser.parse_type(type,require_eof:true)
  meta.merge(offset:call.location.start_offset,guard:,nonnil:,needs:,type:,active:(needs & held).empty?,verified:false)
end
File.write(out,JSON.pretty_generate({owners:,rows:,held:,common_result:"untyped",scope:"reviewed gem sources, not observed dispatch"}))
p rows.select{|r|r[:active]}.map{|r|r[:type]}.tally
