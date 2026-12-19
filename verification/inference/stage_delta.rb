# frozen_string_literal: true
require "json"

# Compare paired before/after stage matrices on the entire same population.
# Equal net gains can hide both replacement and loss of previous derivations.
module StageDelta
  module_function

  def compare(records,total:)
    raise ArgumentError unless records.size == total && total.positive?
    seen = {}
    detail = records.map do |record|
      pos = record.fetch("position")
      raise ArgumentError unless pos.size == 4 && pos.first(3).none?(&:nil?) && !seen.key?(pos)
      seen[pos] = true
      values = record.fetch("values")
      raise ArgumentError unless values.size == 4 && values.map { _1.fetch("key") }.uniq.one?
      states = values.map do |v|
        grade = v.fetch("grade")
        raise ArgumentError unless %w[unknown void other conversion class-test].include?(grade)
        grade != "unknown"
      end
      types = values.map { _1.fetch("type") }
      old,newer = [0,2].map do |i|
        if states[i] != states[i+1]
          states[i] ? :lost : :gained
        elsif types[i] != types[i+1]
          states[i] ? :changed : :unknown_change
        else
          :stable
        end
      end
      {position:pos,key:values.first["key"],slot:pos.last.nil? ? :return : :parameter,
       types:,states:,old:,newer:}
    end
    counts = 4.times.map { |i| detail.count { _1[:states][i] } }
    {total:,counts:,net:[counts[1]-counts[0],counts[3]-counts[2]],
     transitions:detail.map { [_1[:old],_1[:newer]].join("/") }.tally,
     changes:detail.reject { _1[:types].uniq.size == 1 && _1[:states].uniq.size == 1 }}
  end
end

if $PROGRAM_NAME == __FILE__
  data = JSON.parse(File.read(ARGV.fetch(0)))
  puts JSON.generate(StageDelta.compare(data.fetch("records"),total:Integer(ARGV.fetch(1))))
end
