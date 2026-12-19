# frozen_string_literal: true
require "fileutils"
app,dest = ARGV
Dir.mkdir(dest)
%w[app test config bin db vendor Gemfile Gemfile.lock Rakefile Steepfile].each { FileUtils.cp_r("#{app}/#{_1}",dest) }
File.write("#{dest}/test/support/aggregate_examples.rb",<<~SRC)
  class AggregateExamples
    def totals(external)
      Order.group(:status).count
      Order.where(status: :paid).count
      Order.group(:status).where(status: :paid).sum(:total)
      Order.where(status: :paid).sum(:total)
      Order.group(:status).maximum(:total)
      Order.where(status: :paid).maximum(:total)
      external.count
      relation = Order.group(:status)
      relation.count
      other = Order.where(status: :paid)
      other.count
      Order.where(status: :paid).merge(external).count
    end
  end
SRC
