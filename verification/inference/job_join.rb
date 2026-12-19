# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")

def canonical(app,dir)
  Inventory.measure(app,dir).each do |r|
    next unless r[:block]
    block = r[:member].overloads.first.method_type.block
    r[:types][-2] = block.location.source if block
  end
end

prior,contexts,app,baseline,report,out = ARGV
Dir.mkdir(out)
prior_sig = "#{prior}/sig/sigfactory"
inputs = {}
%w[app test].each do |dir|
  Dir.glob("#{dir}/**/*.rb",base:prior).each do |path|
    raise path unless FileUtils.compare_file("#{prior}/#{path}","#{app}/#{path}")
    inputs[path] = Digest::SHA256.file("#{app}/#{path}").hexdigest
  end
end
Dir.glob("**/*.rbs",base:prior_sig).each do |path|
  raise path unless FileUtils.compare_file("#{prior_sig}/#{path}","#{baseline}/#{path}")
  inputs[path] = Digest::SHA256.file("#{baseline}/#{path}").hexdigest
end
stages = [baseline,"#{report}/inverse"].map.with_index do |source,i|
  path = "#{out}/stage#{i}"
  Dir.mkdir(path)
  dest = "#{path}/sig"
  FileUtils.cp_r(source,dest)
  FileUtils.cp("#{contexts}/contexts.json",path)
  Dir.glob("**/*.rbs",base:"#{contexts}/sig").each do |file|
    target = "#{dest}/#{file}"
    raise file if File.exist?(target) && !File.exist?("#{prior_sig}/#{file}")
    FileUtils.mkdir_p(File.dirname(target))
    FileUtils.cp("#{contexts}/sig/#{file}",target)
  end
  rows = canonical(app,dest)
  p Inventory.summary(rows)
  rows.map { _1.except(:member,:node) }
end
[canonical(app,"#{report}/inverse"),stages.first].each do |left|
  raise unless left.size == stages.last.size
  left.zip(stages.last).each do |before,after|
    raise unless before.values_at(:key,:site,:sha) == after.values_at(:key,:site,:sha)
    Array(before[:types]).each_with_index { |t,i| raise [before[:key],t,after[:types]].inspect if Inventory.concrete?(t) && t != after[:types][i] }
  end
end
File.write("#{out}/join.json",JSON.pretty_generate({stages:,inputs:,verified:false,
  requires:"unchanged prior obligations and loaded model facts, additive railtie and new sources do not alter existing dispatch"}))
