# frozen_string_literal: true
require "test_helper"
require_relative "tuple_field_join"
Dir.mktmpdir do |root|
  lib = <<~CODE
    module Theme
      def self.icon
        if rand(2) == 0
          :logo
        end
      end
    end
  CODE
  src = <<~CODE
    class Panel
      def display(mode)
        @color = "default"
        return if (@icon = Theme.icon)
        [[1,:blue,"b"],[2,:red,"r"]].each do |id,label,color|
          break if id == mode
          @icon = label
          @color = color
        end
      end
      def icon = @icon
      def color = @color
      def label = @icon&.id2name
      def upper = @color&.upcase
      def invalid = @color&.abs
    end
  CODE
  Probe.write(root,"panel.gemspec",'Gem::Specification.new { |s| s.name = "panel" }')
  Probe.write(root,"lib/panel.rb",src)
  Probe.write(root,"lib/theme.rb",lib)
  %w[init rbs].each do |cmd|
    File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n") if cmd == "rbs"
    status,_,err = Shop.sigfactory(root,cmd)
    raise err unless status.zero?
  end
  file = File.join(root,"sig/sigfactory/panel.rbs")
  base = File.read(file)
  call = Prism.parse(src).value.breadth_first_search { |n| Prism::CallNode === n && n.name == :icon }
  fn = Prism.parse(lib).value.breadth_first_search { |n| Prism::DefNode === n }
  target = TupleFieldJoin.helper(fn)
  key = [Digest::SHA256.hexdigest(src),call.location.start_offset,call.receiver.name,call.name]
  facts = TupleFieldJoin.fields(src,{key=>target},closed:true)
  raise unless facts.size == 2
  [:base,:readers,:fields,:consumers,:joint].each do |stage|
    text = base.dup
    unless stage == :base
      facts.each do |name,fact|
        text.sub!(/(def #{name.to_s.delete_prefix("@")}: .* -> ).*$/, "\\1(#{fact[:type]})")
        if [:fields,:joint].include?(stage) && text.include?("#{name}:")
          text.sub!(/  #{name}: .*$/, "  #{name}: #{fact[:type]}")
        end
      end
    end
    if [:consumers,:joint].include?(stage)
      text = base.dup if stage == :consumers
      Prism.parse(src).value.statements.body.first.body.body.grep(Prism::DefNode).each do |fn|
        next unless fn.body.body.one?
        call = fn.body.body.first
        next unless Prism::CallNode === call && call.safe_navigation? && !call.arguments && !call.block
        next unless Prism::InstanceVariableReadNode === call.receiver
        field = facts[call.receiver.name] or next
        type = field[:type].delete_suffix(" | nil")
        result = TupleColumns.contract(type,call.name) or next
        text.sub!(/(def #{fn.name}: .* -> )untyped$/, "\\1(#{result.first} | nil)") or raise text
      end
    end
    raise if stage != :base && text == base
    File.write(file,text)
    project = Shop.project(root)
    errors = project.diagnostics.map { |d,_| [d.line,d.message] }
    raise unless project.failed.empty?
    puts JSON.generate(stage:,checker:project.class.name,types:text.lines.grep(/def |@/),errors:)
  end
  require File.join(root,"lib/theme.rb")
  require File.join(root,"lib/panel.rb")
  [0,1].product([1,2,3]).each do |draw,mode|
    Theme.define_singleton_method(:rand) { |_| draw }
    panel = Panel.new
    raise unless panel.label.nil? && panel.upper.nil?
    panel.display(mode)
    expected = draw.zero? ? ["logo","DEFAULT"] : [[nil,"DEFAULT"],["blue","B"],["red","R"]][mode-1]
    raise unless [panel.label,panel.upper] == expected
    begin
      panel.invalid
      raise "unexpected success"
    rescue NoMethodError => e
      raise unless e.name == :abs && String === e.receiver
    end
  end

end
