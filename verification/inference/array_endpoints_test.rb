# frozen_string_literal: true
require_relative "array_consumers"
ops = [[:shift],[:pop],[:reverse!],[:clear],[:push,"::Integer"],[:push,"nil"]]
checked = 0
(0..5).each do |size|
  ops.repeated_permutation(size) do |steps|
    outcomes = (1..9).map do |length|
      array = Array.new(length,"s")
      steps.each do |op,type|
        if op == :push
          array.push(type == "nil" ? nil : 1)
        else
          array.public_send(op)
        end
      end
      array
    end
    [:first,:last].each do |op|
      actual = outcomes.map { _1.public_send(op) }.map { _1.nil? ? "nil" : "::#{_1.class}" }.to_set
      expected = ArrayConsumers.endpoints(["::String"],steps,op)
      raise [steps,op,expected,actual].inspect unless actual == expected
      checked += 1
    end
  end
end
puts checked

require_relative "result_graph"
dep = ["Owner",:rows]
key = ["Owner",:read]
edge = {dep:,op: :first,updates:[[:push,"::Integer",10],[:reverse!,nil,20]],fallback:"::Integer"}
known = Inference::Answer.new(Set["::Array[::String]"],Set.new)
unknown = Inference::Answer.new(Set.new,Set[:pending])
[:memoized,:compact].each do |op|
  answers = {dep=>known,key=>unknown}
  ArrayConsumers.propagate({key=>edge},answers,[],projections:{dep=>{op:,site:1}})
  raise unless answers[key].settled? == (op == :compact)
end
