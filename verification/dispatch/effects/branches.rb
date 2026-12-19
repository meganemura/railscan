require_relative "cache_alias"

# Keep the local Boolean relation across consecutive guarded statements.
# The typed site is the body_parts call, not the method's complete result.
module Branches
  module_function
  def resolve(src,body,iterator,collector)
    d = CachePath.parse_one(src)
    return unless Prism::DefNode === d && !d.receiver && d.name == :run &&
      d.parameters&.slice == "r, s, flag, other" && Prism::StatementsNode === d.body
    # Require the complete source shape so projection cannot omit earlier
    # observers, dynamic tests, new scopes or effects on skipped paths.
    return unless src.match?(/\Adef run\(r, s, flag, other\); a = r\.stream; b = s\.stream; a\.body; b\.body; [ab]\.write\("z"\) (?:if|unless) flag; (?:flag = other; )?[rs]\.body_parts (?:if|unless) flag; end\z/)
    rows = []
    [true,false].repeated_permutation(2) do |f,g|
      values = {flag:f,other:g}
      code = []
      d.body.body.each do |n|
        if Prism::LocalVariableWriteNode === n && [:flag,:other].include?(n.name)
          value = n.value
          return unless Prism::LocalVariableReadNode === value && values.key?(value.name)
          values[n.name] = values.fetch(value.name)
          next
        end
        if Prism::IfNode === n || Prism::UnlessNode === n
          return if Prism::IfNode === n ? n.subsequent : n.else_clause
          test = Collector.local(n.predicate)
          return unless values.key?(test) && n.statements && n.statements.body.size == 1
          next if values.fetch(test) == (Prism::UnlessNode === n)
          n = n.statements.body.first
        end
        return if n.is_a?(Prism::IfNode) || n.is_a?(Prism::UnlessNode)
        return if n.slice.match?(/\b(flag|other)\b/)
        code << n.slice
      end
      if code.last == "r.body_parts" || code.last == "s.body_parts"
        projected = "def run(r, s); #{code.join('; ')}; end"
        [:same,:distinct].each do |relation|
          path = CacheAlias.analyze(projected,body,iterator,collector,relation:)
          return unless path
          rows << [f,g,relation,path[:keep]]
        end
      else
        # No observer on this path. Only admit the generated terminal
        # guard and an independently supported prefix.
        check = "def run(r, s); #{code.join('; ')}; r.body_parts; end"
        return unless CacheAlias.analyze(check,body,iterator,collector,relation: :same)
      end
    end
    {source:Digest::SHA256.hexdigest(src),paths:rows,keep:!rows.empty? && rows.all?(&:last)}
  end
end

owner = ActionDispatch::Response::Buffer
body = CacheTransfer.source(owner.instance_method(:body))
iterator = CacheTransfer.source(owner.instance_method(:each))
collector = CacheTransfer.source(ActionDispatch::Response.instance_method(:body_parts))
counts = Hash.new(0)
%w[if unless].product(%w[if unless],["", "flag = other; "],%w[a b],%w[r s]).each do |write,read,edit,x,which|
  src = "def run(r, s, flag, other); a = r.stream; b = s.stream; a.body; b.body; #{x}.write(\"z\") #{write} flag; #{edit}#{which}.body_parts #{read} flag; end"
  proof = Branches.resolve(src,body,iterator,collector)
  raise unless proof && proof[:keep] == (write != read && edit.empty?)
  runner = Class.new { class_eval(src) }.new
  [true,false].repeated_permutation(2) do |f,g|
    [:same,:distinct].each do |relation|
      a,b = Array.new(2) do
        input = ["ok"]
        def input.each
          yield("ok") << 65
        end
        ActionDispatch::Response.new(200,{},input)
      end
      out = runner.run(a,relation == :same ? a : b,f,g)
      row = proof[:paths].find { _1.take(3) == [f,g,relation] }
      raise unless row ? out == (row.last ? ["okA"] : ["ok",65]) : out.nil?
    end
  end
  raise if Branches.resolve(src.sub("if flag","if flag.to_s").sub("unless flag","unless flag.to_s"),body,iterator,collector)
  counts[proof[:keep]] += 1
  puts JSON.generate(proof)
end
warn counts.inspect
