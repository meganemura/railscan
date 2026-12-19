# frozen_string_literal: true
require_relative "break_dependents"
require_relative "parameter_projection"

module BreakReplay
  module_function
  def run(root)
    source = File.read(File.join(root,"lib/probe.rb"))
    rbs = File.join(root,"sig/sigfactory/transfers.rbs")
    text = File.read(rbs)
    candidates = BreakTransfer.solve(source).merge(BreakDependents.solve(source))
    fn = Prism.parse(source).value.breadth_first_search { |n| Prism::DefNode === n && n.name == :identity }
    generic = ParameterProjection.derive(fn).fetch(:signature)
    projected = text.sub(/def identity: .*$/,generic.sub(") ->",") ?{ (?) -> untyped } ->"))
    updated = projected.dup
    restricted = projected.dup
    candidates.each do |name,fact|
      if name == :@saved
        updated.sub!(/class .*Transfers.*$/, "\\0\n  @saved: #{fact[:result]}") or raise text
      else
        updated.sub!(/(def #{name}: .* -> )untyped$/, "\\1(#{fact[:result]})") or raise text
        if fact[:rule] == :overwrite || fact[:rule] == :standard_outer_each || fact[:types]&.first&.start_with?("::Array[") && fact[:types].size > 1
          restricted.sub!(/(def #{name}: .* -> )untyped$/, "\\1(#{fact[:result]})") or raise text
        end
      end
    end
    # A consumer alone cannot certify its producer. Exercise both normal
    # values and definitely invalid uses against each exported signature.
    if ENV["CLIENT"]
      File.open(File.join(root,"lib/probe.rb"),"a") do |out|
        out.puts <<~SRC
          value = Transfers.new
          value.valued.upcase
          value.valued.abs
          value.bare.upcase
          value.overwritten.abs
          value.overwritten.upcase
          value.nested.first
          value.nested.upcase
          value.identity("x").upcase
          value.identity("x").abs
          value.conditional(false).upcase
          value.argument.upcase
          value.argument.abs
          value.unknown_api
        SRC
      end
    end
    [text,projected,updated,restricted].each_with_index do |signature,i|
      RBS::Parser.parse_signature(signature)
      File.write(rbs,signature)
      project = Shop.project(root)
      diagnostics = project.diagnostics(["lib/probe.rb"]).map { |d,_| [d.line,d.message] }
      puts JSON.generate(stage:i,checker:project.class.name,diagnostics:,failed:project.failed.keys,signature:)
    end
  ensure
    File.write(File.join(root,"lib/probe.rb"),source) if ENV["CLIENT"] && source
  end
end
