require "json"
require "rbs"
root = ARGV.fetch(0)
class HistogramConsumer
  def initialize(titles)
    counts = {}
    titles.each do |title|
      counts[title] ||= 0
      counts[title] += 1
    end
    @rows = counts.sort_by { |_k,v| v }.reverse_each do |pair|
      break if pair.last >= 2
    end
  end
  attr_reader :rows
  def last_count = @rows&.last&.last
  def last_title = @rows&.last&.first
end
domains = {"known"=>["a","b"],"maybe"=>["a","b",nil],"unbounded"=>["a","b",nil,false,123,:other]}
results = {}
(domains.keys+["changed"]).each do |stem|
  file = "#{root}/#{stem}.rbs"
  declarations = RBS::Parser.parse_signature(File.read(file)).last
  raise unless declarations.one? && declarations.first.name.to_s == "::HistogramConsumer"
  members = declarations.first.members.to_h do |m|
    raise unless m.kind == :instance && m.overloads.one?
    [m.name,m.overloads.first.method_type.to_s]
  end
  expected = {last_title:"() -> ::String?",last_count:"() -> ::Integer?"}
  expected.delete(:last_title) if stem == "unbounded"
  expected.clear if stem == "changed"
  raise unless members == expected && members.size == declarations.first.members.size
  next if stem == "changed"
  examples = (0..3).flat_map { |n| domains.fetch(stem).repeated_permutation(n).to_a }
  rows = examples.map do |titles|
    sample = HistogramConsumer.new(titles)
    key,value = sample.last_title,sample.last_count
    raise unless value.nil? || value.is_a?(Integer)
    raise if members.key?(:last_title) && !key.nil? && !key.is_a?(String)
    [key.class.name,value.class.name]
  end
  results[stem] = rows.tally.to_a
  p [stem,examples.size,rows.uniq]
end
sample = HistogramConsumer.new(["a"])
alias_row = sample.rows.first
alias_row[0] = false
raise unless sample.last_title == false && sample.last_count == 1
alias_row[1] = "bad"
raise unless sample.last_count == "bad"
File.write("#{root}/reads.json",JSON.generate(results))
