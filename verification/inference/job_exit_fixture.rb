# frozen_string_literal: true
require "fileutils"
app,root = ARGV
Dir.mkdir(root)
%w[app test config bin db vendor Steepfile Rakefile Gemfile Gemfile.lock].each { FileUtils.cp_r("#{app}/#{_1}",root) }
{
  "purchase_job"=>'return unless client.orders.exists?',
  "dispatch_job"=>'return false if purchase.line_items.empty?',
  "shipping_job"=>'raise ArgumentError if item.sku.empty?',
  "pair_job"=>'return if cursor.nil?',
  "ping_job"=>'return true if Time.now.sunday?'
}.each do |name,guard|
  path = "#{root}/app/jobs/#{name}.rb"
  lines = File.readlines(path)
  i = lines.index { _1.include?("def perform") }
  lines.insert(i+1,"    #{guard}\n")
  File.write(path,lines.join)
end
