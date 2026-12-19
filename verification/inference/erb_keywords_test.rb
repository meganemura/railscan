require_relative "erb_keywords"

sample = {"helper.rb"=>"module H; def card(**opts); tag.div(**opts); end; end",
  "a.erb"=>'<%= card class: "base", enabled: true do %>',
  "b.erb"=>'<%= card title: "Hello" %>'}
raise unless ErbKeywords.collect(sample).first[:type]=="(::String | bool)"
raise unless ErbKeywords.collect(sample.merge("c.erb"=>'<%= card **params %>')).empty?
raise unless ErbKeywords.collect(sample.merge("c.rb"=>"card(size: 3)")).empty?
raise unless ErbKeywords.collect(sample.merge("c.erb"=>'<%= card value: foo %>')).empty?
raise if ErbKeywords.read('<%= card %>')
raise if ErbKeywords.read('<%= card title: "x", **opts %>')
raise if ErbKeywords.read('<%= card title: "#{x}" %>')
puts "ERB keyword tests OK"
raise unless ErbKeywords.collect(sample.merge("helper.rb"=>"module H; def card(**opts); opts.delete(:data); tag.div(**opts); end; end")).empty?
