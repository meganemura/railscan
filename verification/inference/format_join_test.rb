# frozen_string_literal: true
require_relative "format_join"
stats,records,rows,models = TailComposition.inventory(*ARGV)
_,_,prior = IndependentSignatures.solve(rows,models,ARGV.last)
api = ControllerOrigins.contracts(ARGV.last)
newer = FormatJoin.solve(rows,api)
p [newer.size, newer.keys.size-(newer.keys & prior.keys).size]
p newer.except(*prior.keys).transform_values { _1[:types] }
p (newer.keys & prior.keys).reject { newer[_1][:types].sort == prior[_1][:types].sort }
raise unless newer.size == 26 && newer.except(*prior.keys).size == 11
raise unless (newer.keys & prior.keys).all? { newer[_1][:types].sort == prior[_1][:types].sort }
raise unless newer.fetch(["StoriesController",:instance,:hide])[:types].sort == ["::Integer","::String","nil"]
raise unless newer.fetch(["InboxController",:instance,:all])[:types].sort == ["::String","nil"]
raise if FormatJoin.solve(rows,api,raises:false).key?(["StoryUrlsController",:instance,:latest])
raise if FormatJoin.solve(rows,api.except(:render)).key?(["StoriesController",:instance,:show])
