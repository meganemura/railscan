# frozen_string_literal: true
require "fileutils"
source,dest = ARGV
Dir.mkdir(dest)
%w[app test config bin db vendor Steepfile Rakefile Gemfile Gemfile.lock].each { FileUtils.cp_r("#{source}/#{_1}",dest) }
File.write("#{dest}/app/jobs/batch_job.rb",<<~SRC)
  class BatchJob < ActiveJob::Base
    def perform(customer, label:, limit: 10, audit: false)
      return label.upcase if audit
      customer.orders.where(status: :paid).pluck(:id)
    end
  end
SRC
File.write("#{dest}/app/services/batch_source.rb",<<~SRC)
  class BatchSource
    def run(value)
      BatchJob.perform_later(Customer.first!, label: "paid")
      BatchJob.perform_later(Customer.first!, label: "archive", audit: true, limit: value)
    end
  end
SRC
