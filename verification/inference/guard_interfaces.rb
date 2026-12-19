# frozen_string_literal: true

# An equality operand may be unrelated to self. Require the actual class
# test it receives. A structural signature alone cannot assert truthfulness.
module GuardInterfaces
  def guard_interfaces
    path = File.join(Gem.loaded_specs.fetch("rbs").full_gem_path,"core","kernel.rbs")
    src = File.read(path)
    @guards = {}
    rows.each do |r|
      next unless r[:key][1..] == [:instance,:==] && r[:types] == ["untyped","bool"]
      body = r[:node].body
      next unless body.is_a?(Prism::StatementsNode) && body.body.one?
      expr = body.body.first
      next unless expr.is_a?(Prism::AndNode)
      test = expr.left
      next unless test.is_a?(Prism::CallNode) && !test.block && !test.safe_navigation?
      arg = test.receiver
      next unless arg.is_a?(Prism::LocalVariableReadNode) && r[:params] == [arg.slice]
      guard = {is_a?: "_ConditionalKind", instance_of?: "_ConditionalExact"}[test.name]
      next unless guard && test.arguments&.arguments&.one?
      checked = test.arguments.arguments.first.slice
      next unless checked == "self.class" || "::#{checked}" == r[:key].first
      sig = src.lines.select { _1.strip.start_with?("def #{test.name}: ") }
      next unless sig.one? && sig.first.strip.end_with?("-> bool")
      @guards[guard] = "interface #{guard}\n#{sig.first}end\n"
      change(r,param(r,0),"::#{guard}","class test protocol",
             [r[:sha],test.slice,expr.right.slice,Digest::SHA256.hexdigest(src),sig.first.strip,
              "ordinary truthful Kernel test, stable class and reader lookup; caller supports this test"])
    end
  end

  def emit_guards(dest)
    return unless @guards&.any?
    path = "#{dest}/conditional_class_tests.rbs"
    raise if File.exist?(path)
    text = @guards.values.join
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
