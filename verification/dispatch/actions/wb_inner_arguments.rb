require "digest"
require "json"
require "prism"
require "rbs"

# Replay a deliberately small normal-flow language. Stop at an unknown
# statement. No implicit traversal of blocks, rescue clauses or else paths.
class ArgumentReplay
  def initialize(rows,edges,held)
    @rows=rows
    @edges=edges
    @held=held
  end

  def replay(source,method)
    @source=source
    env=source["slots"].to_h.filter_map { |k,t| [k.delete_prefix("param:").to_sym,t] if k.start_with?("param:") }.to_h
    walk(method.body,env)
  end

  def walk(body,env)
    body.body.each do |node|
      case node
      when Prism::LocalVariableWriteNode
        value=evaluate(node.value,env)
        break unless value
        env[node.name]=value
      when Prism::IfNode
        test=node.predicate
        if Prism::LocalVariableWriteNode===test
          value=evaluate(test.value,env)
          if value=="::String?" && !@held.include?("truth")
            start=@edges.select { |e| e["caller"]==@source["name"] && !e["argument"] }
            walk(node.statements,env.merge(test.name=>"::String"))
            start.each { |e| e["guard_result"]=test.value.name.to_s if e["argument"] }
          end
        elsif Prism::CallNode===test && test.name==:present? && Prism::LocalVariableReadNode===test.receiver &&
              !test.block && !test.arguments && env[test.receiver.name]=="::User?"
          walk(node.statements,env.dup)
        end
        break
      when Prism::CallNode
        evaluate(node,env)
        break
      else
        break
      end
    end
  end

  def evaluate(n,env)
    return unless Prism::CallNode===n && !n.block && !n.safe_navigation?
    if n.receiver
      r=n.receiver
      if n.name==:scrub && !n.arguments && Prism::CallNode===r && r.name==:to_s &&
         !r.block && !r.arguments && !r.safe_navigation? && Prism::LocalVariableReadNode===r.receiver &&
         env[r.receiver.name]=="::request_value" && !@held.include?("string")
        return "::String"
      end
      evaluate(r,env)
      return nil
    end
    loc=n.location
    site=[@source["site"].first,loc.start_line,loc.start_column]
    edge=@edges.find { |e| e["site"]==site && e["callee"]==n.name.to_s && e["caller"]==@source["name"] }
    return unless edge && edge["conditional_result"]
    target=@rows.fetch([edge["owner"],edge["callee"]])
    formal=target.fetch("slots").to_h.reject { |k,_| k=="result" }
    return unless formal.size==1
    expected=formal.values.first
    args=n.arguments&.arguments || []
    if args.empty?
      return unless n.name==:accessable_or_published_books && !@held.include?("default")
      actual="::User?"
      rule="independent default"
    elsif args.one? && Prism::LocalVariableReadNode===args.first
      actual=env[args.first.name]
      rule="local"
    elsif args.one? && Prism::KeywordHashNode===args.first && args.first.elements.one?
      splat=args.first.elements.first
      return unless Prism::AssocSplatNode===splat && Prism::LocalVariableReadNode===splat.value && !@held.include?("keywords")
      actual=env[splat.value.name]
      rule="keyword values"
    else
      return
    end
    return unless actual && ![actual,expected].include?("untyped")
    type=RBS::Parser.parse_type(expected,require_eof:true)
    return unless actual==expected || (RBS::Types::Union===type && type.types.map(&:to_s).include?(actual))
    edge["argument"]={actual:actual,expected:expected,rule:rule}
    edge["conditional_result"]
  end
end

root,hosts,inner,out=ARGV
proof=JSON.parse(File.read(inner))
raise unless proof.fetch("inputs").first==Digest::SHA256.file(hosts).hexdigest
rows=JSON.parse(File.read(hosts)).fetch("rows").to_h { |r| [[r["owner"],r["name"]],r] }
edges=proof.fetch("edges")
held=ENV.fetch("HOLD","").split(",")
engine=ArgumentReplay.new(rows,edges,held)
rows.each_value do |row|
  tree=Prism.parse_file(root+"/"+row["site"].first)
  n=tree.value.breadth_first_search { |m| Prism::DefNode===m && Digest::SHA256.hexdigest(m.slice)==row["body"] }
  raise unless tree.success? && n
  if n.name==:accessable_or_published_books
    raise unless n.parameters.slice=="user: Current.user"
  end
  if edges.any? { |e| [e["callee"],e["caller"]].include?(row["name"]) }
    params=row["slots"].to_h.keys.grep(/^param:/).map { |s| s.delete_prefix("param:") }
    raise unless params.one?
    actual=n.parameters.slice
    raise unless case params.first
    when "terms" then actual=="terms"
    when "options" then actual=="**options"
    when "user" then actual=="user: Current.user"
    end
  end
  engine.replay(row,n) if edges.any? { |e| e["caller"]==row["name"] }
end
edges.each { |e| e["conditional_result"]=nil unless e["argument"] }
# Keep independent declaration compatibility distinct from composable results.
loop do
  changed=false
  edges.each do |edge|
    next unless edge["conditional_result"]
    depends_on_missing=edges.any? do |other|
      next false if other["conditional_result"] || other["owner"]!=edge["owner"]
      in_body=other["caller"]==edge["callee"]
      guard=edge["guard_result"] && other["caller"]==edge["caller"] && other["callee"]==edge["guard_result"]
      in_body || guard
    end
    if depends_on_missing
      edge["conditional_result"]=nil
      changed=true
    end
  end
  break unless changed
end
p [:composable,edges.count { |e| e["conditional_result"] }]
p [held,edges.count { |e| e["argument"] },edges.reject { |e| e["argument"] }.map { |e| e["callee"] }]
File.write(out,JSON.pretty_generate(proof.merge(held:held,extra:["pinned parameter shapes and contracts, ordinary to_s and String#scrub, Current.user optional",
  "keyword value inclusion only; allowed keys and downstream callback effects not proved"])))
