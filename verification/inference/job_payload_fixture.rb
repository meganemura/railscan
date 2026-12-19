# frozen_string_literal: true
require "fileutils"
app,dest = ARGV
Dir.mkdir(dest)
%w[app test config bin db vendor Steepfile Rakefile Gemfile Gemfile.lock].each { FileUtils.cp_r("#{app}/#{_1}",dest) }
File.write("#{dest}/app/jobs/export_job.rb",<<~SRC)
  class ExportJob < ActiveJob::Base
    def perform(payload)
      payload[:customer].orders.first!.line_items.map { |item| item.sku.upcase }
    end
  end
SRC
File.write("#{dest}/app/services/exports.rb",<<~SRC)
  class Exports
    def schedule(cursor)
      ExportJob.perform_later({customer: Customer.first!, cursor: cursor})
      ExportJob.perform_later({cursor: "ready", customer: Customer.last!})
    end
  end
SRC
