# frozen_string_literal: true
require_relative "flag_context"
src = <<~SOURCE
  def apply
    error = if !(item = find_item)
      "missing"
    elsif item.hidden?
      "hidden"
    end
    if error
      notify(error)
      return
    end
    persist(item)
  end
  def persist(value)
    return nil if value.nil?
    write(value)
    value
  end
SOURCE
check = lambda do |text,duplicate=false|
  parsed = Prism.parse(text)
  raise unless parsed.success?
  fn,callee = parsed.value.statements.body
  dispatch = {text.index("persist")=>[[:persist,Digest::SHA256.hexdigest(callee.slice)]]*(duplicate ? 2 : 1)}
  FlagContext.solve(fn,callee,dispatch,source:text.index("find_item"),result:"::Item?",target:["::Index",false,"find_item"])
end
fact = check.call(src)
raise unless fact.values_at(:input,:call_result,:normal) == ["::Item","::Item","::Item?"]
raise if check.call(src,true)
raise if check.call(src.sub("write(value)","return nil"))
raise if check.call(src.sub("notify(error)","return 3"))
raise if check.call(src.sub("persist(item)","persist(nil)"))
raise if check.call(src.sub("return\n","return 5\n"))
puts fact.inspect

if ARGV.first
  require "json"
  model = JSON.parse(File.read(ARGV.first)).fetch("models").find { _1["name"] == "LineItem" }
  project = lambda do |name,owner="LineItem::GeneratedAttributeMethods"|
    text = src.sub(/    elsif item.hidden\?\n      "hidden"\n/, "").sub("persist(item)", "persist(item.#{name})")
    fn,callee = Prism.parse(text).value.statements.body
    hits = {text.index("persist")=>[[:persist,Digest::SHA256.hexdigest(callee.slice)]],
      text.index("item.#{name}")+5=>[[owner,name]]}
    FlagContext.solve(fn,callee,hits,columns:model,source:text.index("find_item"),
      result:"::LineItem?",target:["::Index",false,"find_item"])
  end
  {sku:"::String?",quantity:"::Integer?"}.each do |key,type|
    fact = project.call(key)
    raise unless fact.values_at(:input,:call_result,:normal) == [type]*3
    puts "#{key}: #{type}"
  end
  raise if project.call(:unit_price) || project.call(:sku,"Override")
end

if ARGV.first
  pair = lambda do |args,body="return second if first.nil?; first"|
    text = src.split("def persist").first.sub(/    elsif item.hidden\?\n      "hidden"\n/, "").sub("persist(item)","persist(#{args})") +
      "def persist(first,second); #{body}; end"
    fn,callee = Prism.parse(text).value.statements.body
    hits = {text.index("persist")=>[[:persist,Digest::SHA256.hexdigest(callee.slice)]]}
    [:sku,:quantity].each do |key|
      i = text.index("item.#{key}")
      hits[i+5] = [["LineItem::GeneratedAttributeMethods",key]] if i
    end
    FlagContext.solve(fn,callee,hits,columns:model,source:text.index("find_item"),
      result:"::LineItem?",target:["::Index",false,"find_item"])
  end
  both = pair.call("item.sku,item.quantity")
  raise unless both[:call_result] == "(::String | ::Integer)?"
  raise unless pair.call("item,item.quantity")[:call_result] == "::LineItem"
  other = pair.call("item.sku,item")
  raise unless other[:call_result] == "::String | ::LineItem" && other[:normal] == "(::String | ::LineItem)?"
  raise if pair.call("item.sku,item","return second if first; first")
  raise if pair.call("item.sku,item.unit_price")
end

if ARGV.first
  row = Struct.new(:sku,:quantity)
  ["item.sku,item.quantity","item,item.quantity","item.sku,item",
   "persist(item.sku,item.quantity),item","item.sku,persist(item.quantity,item)"].each do |args|
    text = <<~CODE
      def apply
        error = if !(item = find_item)
          "missing"
        end
        if error
          return
        end
        persist(#{args})
      end
      def persist(first,second)
        return second if first.nil?
        first
      end
    CODE
    fn,callee = Prism.parse(text).value.statements.body
    dispatch = {}
    text.scan(/persist\(|sku|quantity/) do
      match = Regexp.last_match
      dispatch[match.begin(0)] = match[0] == "persist(" ? [[:persist,Digest::SHA256.hexdigest(callee.slice)]] :
        [["LineItem::GeneratedAttributeMethods",match[0].to_sym]]
    end
    solve = -> { FlagContext.solve(fn,callee,dispatch,columns:model,source:text.index("find_item"),
      result:"::LineItem?",target:["::Index",false,"find_item"]) }
    fact = solve.call
    klass = Class.new { attr_accessor :find_item }
    klass.class_eval(text)
    obj = klass.new
    values = [nil,row.new(nil,nil),row.new("A",nil),row.new(nil,3),row.new("A",3)].map do |item|
      obj.find_item = item
      value = obj.apply
      value.nil? ? "nil" : row === value ? "::LineItem" : "::#{value.class}"
    end
    raise unless values.uniq.sort == (fact[:normal].scan(/::\w+/)+["nil"]).sort
    raise unless values.drop(1).uniq.sort == (fact[:call_result].scan(/::\w+/)+(fact[:call_result].end_with?("?") ? ["nil"] : [])).sort
    dispatch.delete(text.rindex("persist(",text.index("def persist")-1))
    raise if solve.call
    puts [args,fact[:normal]].inspect
  end
end
