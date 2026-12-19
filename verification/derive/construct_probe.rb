# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
root,sig,out = ARGV
rows = Inventory.measure(root,sig)
raise unless Inventory.summary(rows).values_at(:methods,:slots,:typed) == [81,136,127]
args = {"::Money"=>"1","::Parcel"=>"weight: 1","::TypedId"=>"1","::TypedId::Type"=>"::TypedId",
  "::Checkout"=>"::Customer.new","::Payments::CardCharge"=>"::Order.new","::ReceiptLink"=>"1",
  "::Restock"=>"::Customer.new","::ShippingQuote"=>"::Parcel.new(1)"}
Dir.mkdir(out)
FileUtils.cp_r("#{root}/.sigfactory",out)
FileUtils.cp("#{root}/Steepfile",out)
%w[app test].each { Dir.mkdir("#{out}/#{_1}") }
log = []
File.open("#{out}/app/probes.rb","w") do |f|
  rows.select { _1[:status] == :partial }.each_with_index do |r,i|
    owner,kind,name = r[:key]
    raise unless kind == :instance && name == :initialize && r[:decl].end_with?("-> void")
    input = args.delete(owner) or raise
    invalid = owner == "::Parcel" ? "weight: nil" : "nil"
    f.puts "::Probe.take#{i}(#{owner}.new(#{input}))", "::Probe.reject(#{owner}.new(#{input}))",
      "#{owner}.new()", "#{owner}.new(#{invalid})"
    log << r.slice(:key,:path,:site,:sha,:decl,:file).merge(input:input,start:4*i+1)
  end
end
raise unless args.empty?
File.write("#{out}/trace.json",JSON.pretty_generate(log))
%w[keep drop].each do |view|
  target = "#{out}/#{view}"
  FileUtils.cp_r(sig,target)
  File.open("#{target}/oracle.rbs","wx") do |io|
    io.puts "class ::Probe", "  def self.reject: (nil) -> void"
    log.each_with_index do |row,i|
      io.puts "  def self.take#{i}: (#{row[:key].first}) -> void"
      next if view == "keep"
      path = "#{target}/#{row[:file]}"
      text = File.read(path)
      raise unless text.sub!("  #{row[:decl]}\n","")
      RBS::Parser.parse_signature(text)
      File.write(path,text)
    end
    io.puts "end"
  end
end
