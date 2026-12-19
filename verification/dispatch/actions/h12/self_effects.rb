# Candidate effects in one lexical file. Missing targets are premises,
# never a proof that no other receiver or callback can write this slot.
class SelfEffects
  def initialize(ast)
    @defs=Hash.new{|h,k|h[k]=[]}
    @aliases=Hash.new{|h,k|h[k]=[]}
    ast.breadth_first_search do |n|
      @defs[n.name]<<n if Prism::DefNode===n && !n.receiver
      if Prism::AliasMethodNode===n && n.new_name.respond_to?(:unescaped) && n.old_name.respond_to?(:unescaped)
        @aliases[n.new_name.unescaped.to_sym]<<n.old_name.unescaped.to_sym
      end
      false
    end
  end

  def between(body,after,before,slot)
    pending=[]
    hits=[]
    seen={}
    scan=lambda do |tree,lo,hi|
      tree.breadth_first_search do |n|
        next false if n.location.start_offset<lo || n.location.start_offset>=hi
        if n.type.to_s.start_with?("instance_variable") && !n.is_a?(Prism::InstanceVariableReadNode) && n.respond_to?(:name) && n.name==slot
          hits<<[n.location.start_line,n.type]
        elsif Prism::CallNode===n && (!n.receiver || Prism::SelfNode===n.receiver)
          selector=n.name
          if %i[send public_send __send__].include?(selector)
            key=n.arguments&.arguments&.first
            selector=key.respond_to?(:unescaped) ? key.unescaped.to_sym : :__unknown_send__
          end
          if %i[instance_variable_set remove_instance_variable __unknown_send__].include?(selector)
            hits<<[n.location.start_line,selector]
          end
          pending<<selector
        end
        false
      end
    end
    scan.call(body,after,before)
    until pending.empty?
      name=pending.pop
      next if seen.key?(name)
      seen[name]=@defs[name].map{|n|n.location.start_line}
      pending.concat(@aliases[name])
      @defs[name].each{|n|scan.call(n,0,n.location.end_offset)}
    end
    {hits:,seen:}
  end
end
