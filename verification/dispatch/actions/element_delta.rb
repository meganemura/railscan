require "rbs"
require "json"
module ElementDelta
  extend self
  def members(src)
    n=RBS::Parser.parse_type(src,require_eof:true)
    (RBS::Types::Union===n ? n.types : [n]).map(&:to_s).sort
  end

  def cosmetic(a,b)
    return true if a==b
    m=a.match(/\AType `([^\x60]+)`(.*)\z/)
    n=b.match(/\AType `([^\x60]+)`(.*)\z/)
    m && n && m[2]==n[2] && members(m[1])==members(n[1])
  end

  def verify(d,plans)
    raise unless %w[missing added].all? { d.fetch(_1).empty? }
    added=d.fetch("errors_added")
    removed=d.fetch("errors_removed")
    raise unless added.size==removed.size
    added.zip(removed).each do |((path,a),count),((old,b),num)|
      keys=%w[header message]
      raise unless count==num && path==old && a.except(*keys)==b.except(*keys) && keys.all? { cosmetic(a.fetch(_1),b.fetch(_1)) }
    end
    changes=d.fetch("drift").map do |site,a,b|
      raise site.inspect unless Hash===a && Hash===b && a.except("return_type")==b.except("return_type")
      old,new=[a,b].map { members(_1.fetch("return_type")) }
      next "permutation" if old==new
      allowed=plans.any? do |p|
        owner,_,name=p.fetch("key")
        ids=[owner+"."+name]+p.fetch("ids").grep(/\A::/)
        (a["method_decls"]==[ids.first] || (p["edges"].any? { |e| e["site"].values_at(0,2,3,4)==site && e["candidates"]==a["method_decls"] })) &&
          old==members(p["from"]) && new==members(p["to"])
      end
      raise site.inspect unless allowed
      "projected element"
    end
    {diagnostic_permutations:added.size,changes:changes.tally}
  end
end
if __FILE__==$PROGRAM_NAME
  d,plans=ARGV
  p ElementDelta.verify(JSON.parse(File.read(d)),plans ? JSON.parse(File.read(plans))["plans"] : [])
end
