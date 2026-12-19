require "sigfactory/assigned"
require "json"
files = {
  "a.rb" => <<~APP,
    class A < External
      attr_reader :first
      def put; @first = 1; @second = 1; end
    end
    class B < A
      attr_accessor :second
    end
    class C < B
      def put; @first = 1; end
    end
    module Concern
      attr_reader :third
    end
    class Cycle < Loop; end
    class Loop < Cycle; attr_reader :first; end
    class Separate
      def put; @first = 1; end
    end
  APP
  "b.rb" => "class B; attr_reader :next; end; class Other; attr_reader dynamic; end"
}
r = Random.new(1522)
100.times do |i|
  parent = i.zero? ? "A" : "Host#{r.rand(i)}"
  files["host#{i}.rb"]="class Host#{i} < #{parent}; attr_reader :x#{i%5}; def put; @x#{r.rand(5)} = 1; end; end"
end
code = Sigfactory::Assigned::Code.new(files)
owners = code.classes.keys+["::External","::Missing"]
data = owners.map do |owner|
  family = code.family(owner)
  raise unless family == code.classes.keys.select { code.descends?(_1,owner) }
  flags = [:@first,:@second,:@next,:@third,:@x0,:@x1,:@x2,:@x3,:@x4].map { |n| code.reader?(owner,n) }
  [owner,family,flags]
end
puts JSON.generate([data,Sigfactory::Assigned.variables(files,[]).map(&:to_h)])
