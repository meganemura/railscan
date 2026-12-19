# frozen_string_literal: true
require_relative "delivery_state"
old,current = ARGV
a,b = [old,current].map do |dir|
  flow = DeliveryState.new("#{dir}/overlay",controllers:true)
  flow.rows.map { |row| [row[:key],row[:slots]] }.tally
end
extra = %i[fill fill_optional].map { |id| [["::Annotation",:instance,id],2] }.tally
raise "baseline overlap" unless (extra.keys & a.keys).empty?
raise "lost or duplicated slots" unless a.merge(extra) == b
p [a,b].map { |counts| [counts.values.sum,counts.sum { |(_,slots),count| count*slots }] }
