# frozen_string_literal: true
require_relative "delivery_context"
stats,records,rows,models = TailComposition.inventory(*ARGV)
facts = DeliveryContext.derive(rows,models,ARGV.last)
facts.each { puts JSON.generate(_1) }
p facts.group_by { _1[:target][:key] }.transform_values(&:size)
p facts.count { _1[:returns] }
raise unless stats[:total] == 769 && facts.size == 8 && facts.count { _1[:returns] } == 2
raise unless facts.map { _1[:target][:key] }.uniq.size == 5 && facts.none? { _1[:verified] }
raise unless DeliveryContext.derive(rows,[],ARGV.last).empty?
raise unless DeliveryContext.derive(rows,models,ARGV.last,omit:[:save!]).all? { !_1[:returns] }
job = ["SyncStoryTextJob",:instance,:perform]
path = rows.fetch(job)[:path]
replace = NormalTailGraph.index(path=>File.read(path).sub("StoryText.sync!", "story = nil; StoryText.sync!"))
changed = DeliveryContext.derive(rows.merge(replace),models,ARGV.last)
raise unless changed.size == 7 && changed.none? { _1[:job] == job }
