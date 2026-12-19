require_relative "sites"

# Candidate reduction only. No send in the ordinary VM path from a
# producer return to receiver selection. The source must also be bound to
# the executed ISeq; tracing, escaped bindings and external writes remain.
module Interval
  module_function
  def windows(src)
    work = [RubyVM::InstructionSequence.compile(src)]
    work.each { |iseq| iseq.each_child { |kid| work << kid } }
    work.filter_map do |iseq|
      a = iseq.to_a
      next unless a[12].empty? && a[13].all? { |v| Integer === v || Array === v || v.to_s.start_with?("RUBY_EVENT_") }
      line = nil
      ops = []
      a[13].each do |op|
        line = op if Integer === op
        ops << [line,*op] if Array === op
      end
      [a[4][:code_location],ops]
    end
  rescue SyntaxError
    []
  end

  def sender(op)
    op[2][:mid] if op[1] == :opt_send_without_block && Hash === op[2]
  end

  def classify(row,src)
    return :other unless row[:origin] && row[:factory]
    return :source_changed unless Digest::SHA256.hexdigest(src) == row[:sha]
    return :deferred if row[:captures].any?
    nodes,parents = Sites.index(src)
    return :parse unless nodes
    [row[:selector],row[:strategy]].zip([row[:position],row[:origin]]).each do |name,pos|
      found = nodes.grep(Prism::CallNode).select { |n| n.name == name && n.location.start_line == pos[0] }
      return :ambiguous unless found.one? && Sites.span(found.first) == pos
      if name == row[:selector]
        return :unbound unless Sites.site(found.first,nodes,parents).all? { |k,v| row[k] == v }
      end
    end
    paths = []
    windows(src).each do |loc,ops|
      calls = ops.each_index.select { |i| sender(ops[i]) == row[:selector] && ops[i][0] == row[:position][0] }
      calls.each do |j|
        producers = ops.each_index.select { |i| i < j && ops[i][0] == row[:origin][0] &&
          sender(ops[i]) == row[:strategy] }
        next unless producers.one?
        i = producers.first
        next unless ops[j][2][:flag] == 16
        stage = ops[(i+1)...j]
        if stage.first&.at(1) == :setlocal_WC_0
          next unless stage[1]&.at(1) == :getlocal_WC_0 && stage[0][2] == stage[1][2]
          stage = stage.drop(2)
        end
        next unless stage.size == ops[j][2][:orig_argc] &&
          stage.all? { |x| [:putstring,:putchilledstring,:putobject,:putnil].include?(x[1]) }
        paths << {scope:loc,producer:i,send:j,ops:ops[(i+1)...j].map { |x| x[1] }}
      end
    end
    paths.one? ? paths.first : :unproved_interval
  end
end
if $PROGRAM_NAME == __FILE__
  root = ARGV.fetch(0)
  report = Sites.scan(root,JSON.parse(File.read(ARGV.fetch(1))))
  report[:calls].each do |row|
    next unless row[:factory]
    result = Interval.classify(row,File.binread(File.join(root,row[:path])))
    puts JSON.generate(row.merge(vm:result,manifest:report[:manifest],accepted:false))
  end
end
