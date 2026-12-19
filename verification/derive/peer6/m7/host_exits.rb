def host_exits(out,profiles,refs)
  traces = []
  rows = profiles.map do |key,origin|
    raw = RubyVM::InstructionSequence.of(refs.fetch(key)).to_a
    ins = raw.last.reject{|x|Integer===x || %i[RUBY_EVENT_LINE RUBY_EVENT_CALL RUBY_EVENT_RETURN].include?(x)}
    labels = ins.grep(Symbol)
    raise unless labels.uniq==labels && labels.all?{|l|l.to_s.match?(/\Alabel_\d+\z/)}
    destinations = ins.grep(Array).filter_map{|op|op[1] if %i[jump branchif branchunless branchnil].include?(op.first)}
    raise unless (destinations+raw[11].fetch(:opt,[])-labels).empty? && raw[12].empty?
    traces << ins.map.with_index do |op,i|
      if Symbol===op
        "marker"
      elsif op==[:leave]
        "leave"
      elsif ins[i+1]==[:leave] && [:send,:opt_send_without_block].include?(op.first)
        {send:{key:op[1].fetch(:mid).to_s}}
      elsif op==[:putnil]
        "pushNil"
      else
        "opaque"
      end
    end
    exits = ins.each_index.filter_map do |i|
      next unless ins[i]==[:leave]
      producer = i>0 && ins[i-1]
      case producer
      in [:putnil] then "nil"
      in [:getlocal_WC_0,Integer] then "local"
      in [:opt_send_without_block, Hash] | [:send, Hash, _] then producer[1].fetch(:mid).to_s
      else "unknown"
      end
    end
    [key,origin,exits,raw[12].size]
  end
  File.write("#{out}/exits.json",JSON.generate(rows))
  File.write("#{out}/traces.json",JSON.generate(traces))
  p rows.flat_map{|r|r[2]}.tally
end
