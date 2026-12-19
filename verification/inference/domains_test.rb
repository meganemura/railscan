# frozen_string_literal: true
require "json"
require_relative "merge_domains"
report = JSON.parse(File.read(ARGV.fetch(1)))
raise unless report["state"] == report["updated"]
state = report["state"].to_h
raise unless state[["::PagingController","return","cached"]] == "(::Integer)?"
raise unless state[["::PagingController","return","after_reset"]] == "::Integer"
raise unless state[["::QueryOptions","return","number"]] == "(::Integer)?"
raise if state.key?(["::PagingController","ivar","@page"])
key = ["::Sample",:ivar,:@value]
consumer = ["::Sample",:return,:value]
previous = {key=>"(::Money)?"}
proof = []
MergeDomains.add(previous,proof,[{key=>"::Integer",consumer=>"::Integer"},[]],:test)
raise unless previous == {key=>"(::Money)?"} && proof.first[:conflicts] == [key]
