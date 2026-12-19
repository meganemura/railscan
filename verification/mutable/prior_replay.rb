# frozen_string_literal: true

require_relative "prior_inputs"
require_relative "interval_peer"

def source(code, time)
  bind = code[/b = [ab]/]
  code.sub("b=[ParcelTicket.new]; ", "b=[ParcelTicket.new]; register(a,b,-> { b }); ")
      .sub(bind, time == :before ? "deliver(b); #{bind}" : "#{bind}; deliver(b)")
      .gsub("{ |x|", "{ |x| step;")
end

def probe(code)
  size = code[/; a=\[(.*?)\]/,1].split(",").size
  src, body, read = code.match(/([ab])\.each \{ \|x\| (.*?) \}; ([ab])\.each/).captures
  dest, guard, n = body.match(/([ab]) << other if ([ab])\.length == (\d+)/).captures
  [size, src == "b", dest == "b", guard == "b", body.include?("b = b"), n.to_i, body.start_with?("b ="), read == "b"]
end

samples = {}
reports = {}
counts = Hash.new(0)
rows = []
CASES.each_with_index do |code, i|
  q = probe(code)
  pair = %i[before after].map do |time|
    body = source(code, time)
    Once.class_eval("def run#{i}(other); #{body}; end")
    [1,3,20].each do |width|
      changed = body.sub(/}; ([ab])\.each/) do
        dst = Regexp.last_match(1)
        "}; #{dst}[0,#{width}] = [ParcelTicket.new]; #{dst}.each"
      end
      raise "missing read" if changed == body
      Once.class_eval("def run#{i}_#{width}(other); #{changed}; end")
    end
    MODES.map do |mode|
      result = Once.new.exercise(i, mode)
      label = result == :limit ? :limit : result.all?(:token) ? :safe : :foreign
      counts[[time,label]] += 1
      [1,3,20].each do |width|
        actual = Once.new.exercise("#{i}_#{width}", mode)
        if label == :limit
          counts[:cut_now_normal] += 1 if actual != :limit
          next
        end
        expected = result.dup
        expected[0,width] = [:token]
        raise [i,mode,time,width].inspect unless actual == expected
        counts[:source_equal] += 1
      end
      [result, label]
    end
  end
  counts[:flip] += pair.first.zip(pair.last).count { |(_,x),(_,y)| x != y }
  baseline = pair.first.first.last != :limit
  [1,3,20].each do |width|
    keep = true
    indexes = pair.flatten(1).map do |values, label|
      if label == :limit
        keep = false
        next 0
      end
      a = values.take_while { _1 == :token }.size
      n = values.size
      raise "not append-only" unless a > 0 && values.drop(a).none?(:token)
      evidence = reports[[a,n,width]] ||= report(a, n, width)
      values = values.dup
      values[0,width] = [:token]
      ok = baseline && values.all?(:token)
      counts[[width,:partial]] += 1 if ok && width < n
      counts[[width,:recovered]] += 1 if ok && label == :foreign
      keep &&= ok
      key = "some (#{a},#{n},#{evidence},#{ok})"
      samples[key] ||= samples.size + 1
    end
    counts[[width,:all]] += 1 if keep
    rows << "  (⟨#{q.join(',')}⟩,#{width},[#{indexes.join(',')}],#{keep})"
  end
end
raise counts.inspect unless counts[:flip] == 376 && CASES.size == 576
warn counts.inspect
puts "import Prior\nopen Mutable.Interval\nset_option maxRecDepth 10000"
puts "def bank : Array Sample := #[none,#{samples.keys.join(",")}]"
puts "def checkRows (rs : List (Probe × Nat × List Nat × Bool)) : IO Unit := do"
puts '  for (q,w,ids,ok) in rs do'
puts '    unless test q w (ids.map (fun i => bank[i]!)) ok do throw (IO.userError s!"disagreement {repr q} {w}")'
rows.each_slice(72) { |batch| puts "#eval checkRows [\n#{batch.join(",\n")}]"}
