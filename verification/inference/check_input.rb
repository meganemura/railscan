# frozen_string_literal: true
require_relative "setter_input"
require "json"
out = ARGV.fetch(0)
Dir.mkdir(out)
source = <<~SOURCE
  class ConversionProbe
    def []=(key,text)
      @text = text
    end
    def rendered = "html"
    def html=(text)
      :ignored
    end
    def body=(value)
      self[:body] = value.to_s.rstrip
      self.html = rendered
    end
    def external(raw)
      self.body = raw
    end
    def mixed(value)
      self.body = value
    end
    def assignments
      self.body = nil
      self.body = :sym
      self.body = "text "
      self.body = 7
    end
  end
SOURCE
file = File.expand_path("#{out}/probe.rb")
File.write(file,source)
load file
raise unless ConversionProbe.new.assignments == 7
probe = ConversionProbe.new
[nil,7,"x",:token,{}].each { |v| raise unless probe.external(v).equal?(v) }
bad = Object.new
def bad.to_s = 1
begin
  probe.external(bad)
  raise "expected rstrip failure"
rescue NoMethodError => e
  raise unless e.name == :rstrip
end
writer = Prism.parse(source).value.statements.body.first.body.body.find { _1.name == :body= }
proof = SetterInput.derive(writer,File.read(Gem.loaded_specs.fetch("rbs").full_gem_path+"/core/builtin.rbs"))
File.write("#{out}/proof.json",JSON.generate(proof))
{"before"=>"(untyped)","after"=>"(#{proof.fetch(:type)})","generic"=>proof.fetch(:parameter)}.each do |mode,parameter|
  rbs = <<~SIG
    class ConversionProbe
      @text: ::String?
      def []=: (::Symbol, ::String) -> ::String
      def rendered: () -> ::String
      def html=: (::String) -> ::Symbol
      def body=: #{parameter} -> ::String
      def external: (untyped) -> untyped
      def mixed: (::String | ::Integer | nil) -> (::String | ::Integer | nil)
      def assignments: () -> ::Integer
    end
  SIG
  RBS::Parser.parse_signature(rbs)
  File.write("#{out}/#{mode}.rbs",rbs)
end
