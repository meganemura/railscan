# frozen_string_literal: true
require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:term_scores) do |t|
  t.string :word, null:false
  t.float :weight, null:false
end
class TermScore < ActiveRecord::Base
  Pair = Data.define(:signal,:score)
  def self.weights = pluck(:word,:weight).to_h
  def self.tokens(items)
    items.map { |s| Pair.new(s,s.weight) }
  ensure
    nil
  end
  def self.build_all(items,values)
    TermScore.tokens(items).map { |t| new(word:t.signal.word,weight:t.score).adjust(values) }
  end
  def adjust(values)
    self.weight = values.fetch(word)
    self
  end
end
s = TermScore.create!(word:"ruby",weight:3.25)
weights = TermScore.weights
raise unless weights.keys.map(&:class) == [String] && weights.values.map(&:class) == [Float]
[[s],TermScore.where(id:s.id)].each do |collection|
  list = TermScore.build_all(collection,weights)
  raise unless list.size == 1 && list.first.is_a?(TermScore) && list.first.weight == 3.25
end
raise unless TermScore.build_all([],weights).first.nil?
class Foreign
  def map = self
end
raise unless TermScore.build_all(Foreign.new,weights).is_a?(Foreign)
puts "array/relation -> Array[TermScore]; empty first -> nil; arbitrary map -> Foreign"
count = 0
TermScore.in_batches(of:1) do |batch|
  raise unless ActiveRecord::Relation === batch
  batch.each do |row|
    raise unless row.adjust(weights).equal?(row)
    count += 1
  end
end
raise unless count == 1
