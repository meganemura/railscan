# frozen_string_literal: true
require "json"
require "fileutils"
root,source,dir = ARGV
probe = "#{dir}/probe"
Dir.mkdir(probe)
%w[app test].each { Dir.mkdir("#{probe}/#{_1}") }
%w[.sigfactory Steepfile].each { FileUtils.cp_r("#{root}/#{_1}",probe) }
owners = JSON.parse(File.read("#{dir}/requests.json")).map { _1.fetch("owner") }
answers = JSON.parse(File.read("#{dir}/answers.json"))
expr = {"::Coupon"=>"Coupon.new","::String"=>'"v"',"nil"=>"nil","::Integer"=>"1"}
# Fixed union of all offered contexts. Absent interfaces have no factory.
lines = owners.zip(answers.last).flat_map do |owner,values|
  values.map { |t| "EntryReader.#{owner.downcase}.perform(#{expr.fetch(t)}, true)" }
end
File.write("#{probe}/app/probe.rb",lines.join("\n")+"\n")
%w[base changed unknown protocol].zip(answers).each do |label,bounds|
  dst = "#{dir}/#{label}"
  raise if File.exist?(dst)
  FileUtils.cp_r(source,dst)
  defs = owners.zip(bounds).filter_map { |owner,ts| "  def self.#{owner.downcase}: () -> ::_#{owner}Entry" if ts }
  File.open("#{dst}/entry_reader.rbs","wx") do |io|
    io.puts File.read("#{dir}/#{label}.rbs"),"class ::EntryReader",*defs,"end"
  end
end
