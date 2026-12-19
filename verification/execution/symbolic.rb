require "json"
require "open3"

# Print only fixed operations, quoted literals and fresh identifiers.
# No application method, constant lookup or application text is executed.
class PrintProbe
  def initialize
    @ids = {}
  end
  def name(a)
    @ids[a] ||= "v#{@ids.size}"
  end
  def emit(t)
    op,a,x = t.fetch("node").fetch_values("op","arg","xs")
    f = ->(i) { emit(x.fetch(i)) }
    args = ->(xs) { xs.map { |v| emit(v) }.join(",") }
    selector = a.split(":")[-2]
    send_to = ->(rest) { "fake(#{selector.dump},[#{args.call(rest)}])" }
    case op
    when "nil","true","false","self" then op
    when "int" then Integer(a).to_s
    when "sym" then "#{a.dump}.to_sym"
    when "str" then a.dump
    when "get" then name(a)
    when "field" then "@#{name(a)}"
    when "unpack"
      slots = x.drop(1).map do |slot|
        s = slot.fetch("node")
        (s["op"] == "fieldSlot" ? "@" : "") + name(s["arg"])
      end
      "(#{slots.join(",")}#{slots.one? ? "," : ""}=#{f[0]})"
    when "definedField" then "defined?(@#{name(a)})"
    when "let","put" then "(#{op == 'put' ? '@' : ''}#{name(a)}=#{f[0]})"
    when "seq" then "(begin;#{x.map { |z| emit(z) }.join(';')};end)"
    when "array" then "[#{args.call(x)}]"
    when "mergeHash","mergeKeywords"
      entries = x.map do |part|
        kind,items = part.fetch("node").fetch_values("op","xs")
        case kind
        when "spread" then "**probe_hash(#{emit(items.fetch(0))})"
        when "entry" then "#{emit(items.fetch(0))}=>#{emit(items.fetch(1))}"
        else raise kind
        end
      end
      "{#{entries.join(",")}}"
    when "hash","kwargs" then "Hash[#{args.call(x)}]"
    when "interp" then "[#{args.call(x)}].map { |part| String === part ? part : 'symbolic' }.join"
    when "and","or" then "(#{f[0]} #{op == 'and' ? '&&' : '||'} #{f[1]})"
    when "if" then "(if #{f[0]};#{f[1]};else;#{f[2]};end)"
    when "case"
      tests = x[1...-1].each_slice(2).map { |test,rhs| "if fake('===',[#{emit(test['node']['xs'].first)}]);#{emit(rhs)};else;" }
      "(begin;#{f[0]};#{tests.join}#{f[-1]};#{'end;'*tests.size}end)"
    when "return","next","break" then "(begin;#{op} (#{f[0]});end)"
    when "raise" then "raise(#{f[0]})"
    when "exception","literal","range","dispatch","constant" then send_to.call(x)
    when "call","safe_call","setter","safe_setter"
      call = op.end_with?("setter") ? "[#{args.call(x.drop(1))}].last" : send_to.call(x.drop(1))
      "(begin;#{f[0]}#{op.start_with?('safe') ? '&.' : '.'}then { #{call} };end)"
    when "ensure","rescue" then "(begin;#{f[0]};#{op};#{f[1]};end)"
    when "rescueCases"
      protected_body = f[0]
      clauses = x.drop(1).map do |arm|
        h = arm.fetch("node")
        action,*tests = h.fetch("xs")
        condition = tests.map do |test|
          pattern = emit(test.fetch("node").fetch("xs").first)
          "fake('rescue.===',[#{pattern},$!.message])"
        end.join(" || ")
        assignment = h["arg"].empty? ? "" : "#{name(h["arg"])}=$!.message;"
        "if #{condition.empty? ? 'true' : condition};#{assignment}#{emit(action)};else;"
      end
      "(begin;#{protected_body};rescue RuntimeError;#{clauses.join}raise;#{'end;'*clauses.size}end)"
    when "mapSymbol"
      sel = x[1]["node"]["arg"].split(":")[-2]
      "#{f[0]}.map { fake(#{sel.dump},[]) }"
    when "each","map","select","reject","filter","any?","find","tap","then","transaction","sendBlock","safeBlock"
      var = x[1]["node"]["arg"]
      slots = x[1]["node"]["xs"].map { |slot| name(slot["node"]["arg"]) }
      header = var.empty? ? "" : name(var)
      header += ";#{slots.join(",")}" unless slots.empty?
      formal = header.empty? ? "" : "|#{header}|"
      method = case op
      when "transaction" then ".transaction"
      when "sendBlock","safeBlock" then "#{op == 'safeBlock' ? '&.' : '.'}stream([#{args.call(x.drop(3))}])"
      else ".#{op}"
      end
      "#{f[0]}#{method} { #{formal} #{f[2]} }"
    else raise op
    end
  end
  def source(row)
    inputs = row["params"].filter_map(&:last)
    prefix = inputs.map { |v| "#{name(v)}=seed;" }.join
    expr = emit(row["ir"])
    [inputs,"def run(seed);Thread.current[:seed]=seed;#{prefix}#{expr};end"]
  end
  def fields
    @ids.select { |k,_| k.start_with?("@") }
  end
end

module Streams
  refine Object do
    def transaction = yield
    def stream(_)
      yield Thread.current[:seed]
      [Thread.current[:seed]]
    end
  end
end
using Streams
class Symbolic
  def probe_hash(value)
    return value if value.nil? || Hash === value
    raise "TypeError"
  end
  def fake(key,_)
    raise "raised" if key == "raise"
    key == "to_s" ? "symbolic" : [Thread.current[:seed]]
  end
end
def encode(v)
  case v
  when nil then "null"
  when Symbol then {"sym"=>{"s"=>v.to_s}}
  when String then {"str"=>{"s"=>v}}
  when Integer then {"num"=>{"i"=>v}}
  when true,false then {"bool"=>{"b"=>v}}
  when Symbolic then {"obj"=>{"id"=>0}}
  when Array then {"array"=>{"vs"=>v.map { |a| encode(a) }}}
  when Hash then {"hash"=>{"keyword"=>false,"entries"=>v.flat_map { |k,z| [encode(k),encode(z)] }}}
  else raise TypeError
  end
end
rows = JSON.parse(File.read(ARGV.fetch(0))).select { |r| r["ir"] }
cases = rows.map do |r|
  printer = PrintProbe.new
  inputs,src = printer.source(r)
  [printer,src,{tree:r["ir"],inputs:inputs,fields:printer.fields.keys}]
end
out,status = Open3.capture2("lean","--run","Symbolic.lean",stdin_data: cases.map { |c| c.last.to_json }.join("\n")+"\n")
abort out unless status.success?
raise unless out.lines.size == cases.size
counts = Hash.new(0)
matched = {}
out.lines.each_with_index do |line,i|
  printer,src = cases[i]
  k = Class.new(Symbolic)
  begin
    k.class_eval(src)
  rescue SyntaxError => e
    counts["syntax"] += 4
    next
  end
  JSON.parse(line).zip([nil,false,0,[0]]).each do |(result,heap),seed|
    obj = k.new
    printer.fields.each_value { |id| obj.instance_variable_set("@#{id}",seed) } if seed.is_a?(Array)
    begin
      value = {"normal"=>{"v"=>encode(obj.run(seed))}}
    rescue RuntimeError => e
      value = {"raised"=>{"e"=>encode(e.message)}}
    rescue StandardError => e
      counts[(result == "unknown" ? "unknown:" : "different:")+e.class.to_s] += 1
      next
    end
    actual = printer.fields.filter_map do |key,id|
      [key,encode(obj.instance_variable_get("@#{id}"))] if obj.instance_variable_defined?("@#{id}")
    end.to_h
    kind = result == "unknown" ? "unknown" : value == result && heap.to_h == actual ? "match" : "different"
    counts[kind] += 1
    matched[i] = true if kind == "match"
  end
end
raise unless counts.values.sum == 4 * rows.size
counts["matched_defs"] = matched.size
counts["matched_models"] = matched.keys.count { |i| rows[i]["area"] == "models" }
puts counts.to_json
abort "incomplete symbolic comparison" unless matched.size == rows.size &&
  (counts.keys - %w[match matched_defs matched_models unknown:NoMethodError]).empty?
