# frozen_string_literal: true

require "fileutils"
root,source = ARGV
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
Dir.mkdir(root)
%w[app test config bin vendor Gemfile Gemfile.lock Rakefile Steepfile].each do |name|
  FileUtils.cp_r(File.join(source,name),root)
end
FileUtils.mkdir_p(["#{root}/db","#{root}/app/jobs"])
FileUtils.cp("#{source}/db/schema.rb","#{root}/db/schema.rb")
File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
path = "#{root}/config/application.rb"
File.write(path,File.read(path).sub('require "rails"',%q{require "rails"
require "active_job/railtie"}))
File.write("#{root}/app/services/import_feed.rb", <<~SRC)
  class ImportFeed
    def schedule(key)
      PurchaseJob.perform_later(Customer.find_by!(email: key))
    end
  end
SRC
File.write("#{root}/app/jobs/purchase_job.rb", <<~SRC)
  class PurchaseJob < ActiveJob::Base
    def perform(client)
      DispatchJob.perform_later(client.orders.first!)
      client.orders.where(status: :shipped).pluck(:id)
    end
  end
SRC
File.write("#{root}/app/jobs/dispatch_job.rb", <<~SRC)
  class DispatchJob < ActiveJob::Base
    def perform(purchase)
      ShippingJob.perform_later(purchase.line_items.first!)
      purchase.line_items.pluck(:sku)
    end
  end
SRC
File.write("#{root}/app/jobs/shipping_job.rb", <<~SRC)
  class ShippingJob < ActiveJob::Base
    def perform(item)
      item.sku.upcase
    end
  end
SRC
