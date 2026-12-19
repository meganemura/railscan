# frozen_string_literal: true
require_relative "setter_tail"
require "json"
out = ARGV.fetch(0)
Dir.mkdir(out)
source = <<~SOURCE
  class SetterProbe
    def rendered = "html"
    def html=(text)
      :ignored
    end
    def body=(value)
      self.html = rendered
    end
    def assignment
      self.body = 7
    end
  end
SOURCE
file = File.expand_path("#{out}/probe.rb")
File.write(file,source)
load file
obj = SetterProbe.new
raise unless obj.assignment == 7 && obj.public_send(:body=,7) == "html"
defs = Prism.parse(source).value.statements.body.first.body.body
reader,_,writer,_ = defs
raise unless Prism::StringNode === reader.body.body.first
key = ["::SetterProbe",reader.name]
raise unless SetterProbe.instance_method(reader.name).source_location == [file,reader.location.start_line]
site = writer.body.body.last.arguments.arguments.first.location.start_offset
seed = {type:"::String",origin:Digest::SHA256.hexdigest(reader.slice)}
proof = SetterTail.derive(writer,key.first,{site=>[key]},{key=>seed})
File.write("#{out}/proof.json",JSON.generate(proof))
%w[before after].each do |mode|
  rbs = <<~SIG
    class SetterProbe
      def rendered: () -> ::String
      def html=: (::String) -> ::Symbol
      def body=: (untyped) -> #{mode == "before" ? "untyped" : proof.fetch(:type)}
      def assignment: () -> ::Integer
    end
  SIG
  RBS::Parser.parse_signature(rbs)
  File.write("#{out}/#{mode}.rbs",rbs)
end
