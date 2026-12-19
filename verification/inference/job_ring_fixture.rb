# frozen_string_literal: true
load File.expand_path("job_fixture.rb",__dir__)
root = ARGV.first
path = "#{root}/app/jobs/purchase_job.rb"
File.write(path,File.read(path).sub("    DispatchJob.",<<~'INSERT'.lines.map { "    #{_1}" }.join.rstrip))
  AuditJob.perform_later(client) if client.orders.exists?
  DispatchJob.
INSERT
File.write("#{root}/app/jobs/audit_job.rb",<<~SRC)
  class AuditJob < ActiveJob::Base
    def perform(account)
      PurchaseJob.perform_later(account) unless account.orders.exists?
      account.orders.where(status: :paid).pluck(:id)
    end
  end
SRC
