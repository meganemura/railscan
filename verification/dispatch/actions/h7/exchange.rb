# Enumerate finite parallel copies with duplicate sources and distinct destinations.
require "sigfactory/changed_reads"
include Sigfactory
names=%w[a b c]
counts=Hash.new(0)
names.repeated_permutation(3) do |sources|
  names.each_with_index do |receiver,i|
    source=<<~RUBY
      def probe(x)
        a, b, c = x, [], {}
        a, b, c = #{sources.join(", ")}
        return unless x.name
        #{receiver}.clear
        x.name.length
      end
    RUBY
    calls=[4,6].map do |line|
      Parameters::Call.new(path:"p.rb",line:,name:"name",kind:"typed",receiver:nil,receiver_type:nil,
        reached:["::X#name"],arguments:[],keywords:{},spread:nil)
    end
    calls << calls.last.with(name:"length",receiver_type:"::String",reached:["::String#length"])
    flagged=ChangedReads.of({"p.rb"=>source},calls,Set["::X#name"],Set.new).any?
    expected=sources.fetch(i)=="a"
    counts[[expected,flagged]]+=1
  end
end
p counts
raise unless counts=={[true,true]=>27,[false,false]=>54}
