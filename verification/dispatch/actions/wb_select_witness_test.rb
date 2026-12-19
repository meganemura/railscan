require "action_controller"
require_relative "wb_select_witness"
root=ARGV.fetch(0)
raise unless SelectWitness.validate!(root,[])
SelectWitness::NEEDS.each{|dep|raise if SelectWitness.validate!(root,[dep])}
record=Struct.new(:attributes).new({"title"=>"same"})
count=0
[{}, {title:"same"}, {title:"new"}].each do |input|
  [input,ActionController::Parameters.new(input).permit(:title)].each do |params|
    [nil,record].product([true,false]).each do |target,old|
      count+=1
      reads=0
      begin
        path=params.select do |key,value|
          reads+=1
          target.attributes[key.to_s]!=value
        end.present? && old
        raise if path && (reads.zero? || target.nil?)
        raise unless path==(old && input[:title]=="new")
      rescue NoMethodError => e
        raise unless target.nil? && e.name==:attributes && !input.empty?
      end
    end
  end
end
# A nonstandard select can construct nonempty output without invoking the block.
fake=Object.new
def fake.select = {x:1}
hits=0
raise unless fake.select{hits+=1}.present? && hits.zero?
puts "#{count} combinations and #{SelectWitness::NEEDS.size} withdrawals ok"
