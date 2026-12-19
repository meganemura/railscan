# frozen_string_literal: true
require_relative "association_cycle"
require "tmpdir"

facts = Rails.root.join(".sigfactory/facts.json").read
Dir.mktmpdir do |root|
  paths = {Customer=>"#{root}/customer.rb",Order=>"#{root}/order.rb"}
  customer = Customer.new(name:nil)
  proxy = customer.orders
  probes = {[Customer,:orders]=>proxy}
  solve = -> { AssociationCycle.solve(paths,facts,probes:)[:answers] }
  extra = ""
  load_pair = lambda do |expr|
    paths.each do |klass,path|
      klass.define_attribute_methods
      field,tail = klass == Customer ? [:name,expr] : [:note,"customer"]
      text = <<~SOURCE
        def preferred_label
          value = #{field}
          return value unless value.nil?
          #{tail}&.preferred_label
        end
      SOURCE
      text += extra if klass == Customer
      File.write(path,text)
      klass.class_eval(text,path,1)
    end
  end
  %w[first last take].each do |name|
    load_pair.call("orders.#{name}")
    raise if AssociationCycle.solve(paths,facts)[:answers].values.any?(&:settled?)
    answers = solve.call
    raise unless answers.size == 2 && answers.values.all? { _1.settled? && _1.values == Set["::String","nil"] }
    customer.association(:orders).target = []
    raise unless customer.preferred_label.nil?
    customer.association(:orders).target = [Order.new(note:"selected")]
    raise unless customer.preferred_label == "selected"
    proxy.define_singleton_method(name) { :changed }
    raise if solve.call.values.any?(&:settled?)
    proxy.singleton_class.send(:remove_method,name)
    raise unless solve.call == answers
    puts name
  end
  extra = "def labels = orders.map { |row| row.preferred_label }\ndef present_labels = orders.filter_map(&:preferred_label)\n"
  extra += <<~SOURCE
    def initial_label = cleaned.first
    def label_count = cleaned.length
    def no_labels = cleaned.empty?
    def cleaned = labels.compact
  SOURCE
  load_pair.call("orders.first")
  answers = solve.call
  raise unless answers.fetch(["Customer",:labels]).values == Set["::Array[::String | nil]"]
  raise unless answers.fetch(["Customer",:present_labels]).values == Set["::Array[::String]"]
  customer.association(:orders).target = []
  {initial_label:["::String","nil"],label_count:["::Integer"],no_labels:["bool"],cleaned:["::Array[::String]"]}.each do |name,expected|
    answer = answers.fetch(["Customer",name])
    raise unless answer.settled? && answer.values == expected.to_set
  end
  raise unless [customer.initial_label,customer.label_count,customer.no_labels] == [nil,0,true]
  raise unless customer.labels == [] && customer.present_labels == []
  customer.association(:orders).target = [Order.new(note:"a"),Order.new(note:nil),Order.new(note:"b")]
  raise unless customer.labels == ["a",nil,"b"] && customer.present_labels == ["a","b"]
  raise unless [customer.initial_label,customer.label_count,customer.no_labels] == ["a",2,false]
  Customer.define_method(:cleaned) { [] }
  analysis = AssociationCycle.solve(paths,facts,probes:)
  impact = analysis[:impact]
  raise unless impact.one? && impact.first.first == [:unsupported,["Customer",:cleaned]] && impact.first.last.size == 4
  raise unless analysis[:causes].first.values_at(:expression,:reason) == ["cleaned",:changed_definition]
  raise unless solve.call.values.count(&:settled?) == 4
  load_pair.call("orders.first")
  raise unless solve.call == answers
  Order.define_method(:note) { :changed }
  raise unless customer.labels == [:changed]*3
  analysis = AssociationCycle.solve(paths,facts,probes:)
  impact = analysis[:impact]
  raise unless impact.one? && impact.first.first == [:unsupported,["Order",:preferred_label]] && impact.first.last.size == 8
  cause = analysis[:causes].fetch(0)
  raise unless cause.values_at(:expression,:reason,:line) == ["note",:reader_override,2]
  raise unless File.binread(cause[:path],4,cause[:byte]) == "note" && cause[:affected].size == 8
  raise if solve.call.values.any?(&:settled?)
  Order.send(:remove_method,:note)
  raise unless solve.call == answers
  proxy.define_singleton_method(:each) { :changed }
  raise if solve.call.fetch(["Customer",:labels]).settled?
  proxy.singleton_class.send(:remove_method,:each)
  extra += <<~SOURCE
    def sample_labels = labels.first(2)
    def end_labels = cleaned.last(2)
    def summary = sample_labels.join(",")
    def distinct_labels = cleaned.uniq
    def reverse_labels = distinct_labels.reverse
  SOURCE
  load_pair.call("orders.first")
  expected = ["::Array[::String | nil]","::Array[::String]","::String","::Array[::String]","::Array[::String]"]
  names = [:sample_labels,:end_labels,:summary,:distinct_labels,:reverse_labels]
  results = solve.call
  raise unless names.map { results.fetch(["Customer",_1]).values.to_a } == expected.map { [_1] }
  raise unless names.map { customer.public_send(_1) } == [["a",nil],["a","b"],"a,",["a","b"],["b","a"]]
  customer.association(:orders).target = []
  raise unless names.map { customer.public_send(_1) } == [[],[],"",[],[]]
  extra += "def bad_count = labels.first(-1)\n"
  load_pair.call("orders.first")
  bad = solve.call.fetch(["Customer",:bad_count])
  raise if bad.settled?
  raise unless bad.gaps.first.first == :no_normal_exit
  begin
    customer.bad_count
    raise "expected negative count failure"
  rescue ArgumentError
  end
  extra += <<~SOURCE
    def safe_count = labels.first(-1) rescue 0
    def safe_end = labels.last(-2) rescue "none"
    def safe_length = labels.length rescue nil
  SOURCE
  load_pair.call("orders.first")
  current = solve.call
  raise unless current.fetch(["Customer",:safe_count]).values == Set["::Integer"]
  raise unless current.fetch(["Customer",:safe_end]).values == Set["::String"]
  raise unless current.fetch(["Customer",:safe_length]).values == Set["::Integer","nil"]
  raise unless [customer.safe_count,customer.safe_end,customer.safe_length] == [0,"none",0]
  extra += <<~SOURCE
    def strict_label = cleaned.fetch(0)
    def last_or_zero = cleaned.fetch(-1) rescue 0
    def raw_or_zero = labels.fetch(0) rescue 0
  SOURCE
  load_pair.call("orders.first")
  projected = solve.call
  raise unless projected.size == 20 && projected.values.count(&:settled?) == 19
  raise unless projected.fetch(["Customer",:strict_label]).values == Set["::String"]
  raise unless projected.fetch(["Customer",:last_or_zero]).values == Set["::String","::Integer"]
  raise unless projected.fetch(["Customer",:raw_or_zero]).values == Set["::String","::Integer","nil"]
  begin
    customer.strict_label
    raise "missing IndexError"
  rescue IndexError
  end
  raise unless [customer.last_or_zero,customer.raw_or_zero] == [0,0]
  customer.association(:orders).target = [Order.new(note:nil),Order.new(note:"ok")]
  raise unless [customer.strict_label,customer.last_or_zero,customer.raw_or_zero] == ["ok","ok",nil]
  extra += <<~SOURCE
    def guarded_label
      rows = cleaned
      return "empty" if rows.empty?
      rows.first
    end
    def nullable_label
      rows = labels
      return 0 if rows.empty?
      rows.first
    end
    def changed_label
      rows = cleaned
      return "empty" if rows.empty?
      rows.clear
      rows.last
    end
  SOURCE
  load_pair.call("orders.first")
  guarded = solve.call
  raise unless guarded.size == 23 && guarded.values.count(&:settled?) == 22
  raise unless guarded.fetch(["Customer",:guarded_label]).values == Set["::String"]
  raise unless guarded.fetch(["Customer",:nullable_label]).values == Set["::String","nil","::Integer"]
  raise unless guarded.fetch(["Customer",:changed_label]).values == Set["::String","nil"]
  raise unless [customer.guarded_label,customer.nullable_label,customer.changed_label] == ["ok",nil,nil]
  customer.association(:orders).target = []
  raise unless [customer.guarded_label,customer.nullable_label] == ["empty",0]
  extra += <<~SOURCE
    def pushed_label
      rows = cleaned
      return 0 if rows.empty?
      rows.push(3)
      rows.reverse!
      rows.first
    end
    def unknown_change
      rows = cleaned
      return "empty" if rows.empty?
      rows.shift
      rows.first
    end
  SOURCE
  load_pair.call("orders.first")
  report = AssociationCycle.solve(paths,facts,probes:)
  changed = report.fetch(:answers)
  cert = report[:evidence].find { _1[:key] == ["Customer",:pushed_label] && _1[:ownership] }.fetch(:ownership)
  raise unless cert[:fresh] == :compact && cert[:endpoint] == ["::Integer"]
  raise unless cert[:trace].first[:possible_elements] == ["::String","::Integer"]
  original = customer.cleaned
  raise if original.equal?(customer.cleaned)
  raise unless customer.pushed_label == 0 && original.empty?
  if (out = ENV["COLLECTION_OUT"])
    Dir.mkdir(out)
    source = paths.map { |klass,path| "class #{klass.name}\n#{File.read(path)}\nend" }.join("\n")
    File.write("#{out}/models.rb",source)
    %w[before after].each do |mode|
      rbs = changed.group_by { |key,_| key.first }.map do |owner,pairs|
        methods = pairs.map do |(_,name),answer|
          type = mode == "after" && answer.settled? ? answer.values.to_a.sort.join(" | ") : "untyped"
          "  def #{name}: () -> (#{type})"
        end
        ["class ::#{owner}",*methods,"end"].join("\n")
      end.join("\n")
      RBS::Parser.parse_signature(rbs)
      File.write("#{out}/#{mode}.rbs",rbs)
    end
  end
  raise unless changed.size == 25 && changed.values.count(&:settled?) == 24
  raise unless changed.fetch(["Customer",:pushed_label]).values == Set["::Integer"]
  raise unless changed.fetch(["Customer",:unknown_change]).values == Set["::String","nil"]
  raise unless customer.pushed_label == 0
  customer.association(:orders).target = [Order.new(note:"single")]
  original = customer.cleaned
  raise unless customer.pushed_label == 3 && customer.unknown_change.nil?
  raise unless original == ["single"] && customer.cleaned == original
  customer.association(:orders).target = [Order.new(note:"a"),Order.new(note:"b")]
  raise unless customer.unknown_change == "b"
  load_pair.call("orders.first(1)")
  raise if solve.call.values.any?(&:settled?)
end
