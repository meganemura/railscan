# Only expressions over the literal local flag in the closed fixture below.
# A Ruby send, including !, may return either truth value.
require "prism"
require "sigfactory/changed_reads"
include Sigfactory
BOTH=[false,true].freeze

def transfer(node,input)
  case node
  when Prism::TrueNode then [true]
  when Prism::FalseNode, Prism::NilNode then [false]
  when Prism::LocalVariableReadNode then node.name==:flag ? [input] : BOTH
  when Prism::StatementsNode then node.body.one? ? transfer(node.body.first,input) : BOTH
  when Prism::IfNode
    return BOTH unless Prism::ElseNode===node.subsequent
    transfer(node.predicate,input).flat_map do |test|
      transfer(test ? node.statements : node.subsequent.statements,input)
    end.uniq
  else BOTH
  end
end

class StickyFlag
  def ! = self
end

def matches(value,guard)
  (value ? true : false)==(guard=="if")
end

forms=["flag","true","false","nil","flag ? false : true","flag ? true : nil","!flag"]
cases=forms.product(%w[if unless],%w[if unless]).map do |expr,copy,write|
  source="def probe(x,flag)\na=[]\na=x #{copy} flag\nflag=#{expr}\nreturn unless x.name\na.clear #{write} flag\nx.name.length\nend"
  defn=Prism.parse(source).value.statements.body.fetch(0)
  update=defn.body.body.fetch(2).value
  relation=BOTH.map{|input| [input,transfer(update,input)]}
  possible=relation.any?{|input,outputs|matches(input,copy) && outputs.any?{|output|matches(output,write)}}
  instance=Class.new{class_eval(source)}.new
  examples=[nil,true,false,0,StickyFlag.new].map do |flag|
    record=Struct.new(:name){def clear = self.name=nil}.new("ok")
    begin
      instance.probe(record,flag)
      false
    rescue NoMethodError => e
      raise unless e.name==:length && record.name.nil?
      true
    end
  end
  raise if examples.any? && !possible
  calls=[5,7].map do |line|
    Parameters::Call.new(path:"p.rb",line:,name:"name",kind:"typed",receiver:nil,receiver_type:nil,
      reached:["::X#name"],arguments:[],keywords:{},spread:nil)
  end
  calls << calls.last.with(name:"length",receiver_type:"::String",reached:["::String#length"])
  flagged=ChangedReads.of({"p.rb"=>source},calls,Set["::X#name"],Set.new).any?
  {expr:,copy:,write:,relation:,possible:,flagged:,examples:}
end
p cases.group_by{|row|row[:expr]}.transform_values{|rows|rows.map{|r|r.values_at(:flagged,:possible)}.tally}
raise unless cases.count{|r|!r[:possible]}==12
File.write(ARGV.fetch(0),JSON.pretty_generate({cases:,verified:false,rename:false}))
