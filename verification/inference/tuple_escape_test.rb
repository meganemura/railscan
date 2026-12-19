# frozen_string_literal: true
require_relative "tuple_escape"
module RowExample
  SOURCE = <<~CODE
    class RowTable
      def scan(mode)
        return true if mode == :skip
        return if mode == :empty
        [[1,:blue,"blue"],[2,:red,"red"]].each do |id,key,label|
          break if id == mode
          @key = key
          @label = label
        end
      end
    end
  CODE
  def self.infer(src,name=:scan)
    tree = Prism.parse(src)
    raise unless tree.success?
    fn = tree.value.breadth_first_search { |n| Prism::DefNode === n && n.name == name }
    TupleEscape.derive(fn)
  end
end
if $PROGRAM_NAME == __FILE__
  src = RowExample::SOURCE
  result = RowExample.infer(src)
  raise unless result[:signature] == "(::Array[[::Integer, ::Symbol, ::String]] | nil | bool)"
  raise unless result[:columns].values == %w[::Integer ::Symbol ::String]
  raise unless RowExample.infer(src.sub(":red","nil"))[:columns][:key] == "::Symbol | nil"
  ["[1,:blue]","[1,:blue,unknown]","[1,:blue,*values]"].each do |row|
    raise if RowExample.infer(src.sub('[1,:blue,"blue"]',row))
  end
  raise if RowExample.infer(src.sub("break if","break unknown if"))
  raise if RowExample.infer(src.sub("break if","[1].each { break }; break if"))
  ARGV.each do |file|
    proof = RowExample.infer(File.read(file),:set_traffic_style)
    raise unless proof[:signature] == result[:signature] && proof[:origins].size == 4
    p proof
  end
end
