# frozen_string_literal: true
load File.expand_path("relation_fixture.rb",__dir__)
File.write("#{ARGV[1]}/app/services/revenue.rb",<<~SRC)
  class Revenue
    def self.total(scope)
      scope.sum(:total)
    end

    def self.forward(scope)
      Revenue.total(scope)
    end

    def self.paid
      Revenue.forward(Order.where(status: :paid))
    end

    def self.by_status
      Revenue.forward(Order.group(:status))
    end

    def self.from_outside(scope)
      Revenue.forward(scope)
    end
  end
SRC
if ENV["EXTENDED"] == "1"
  File.open("#{ARGV[1]}/test/support/aggregate_examples.rb","a") do |f|
    f.write(<<~SRC)
      class AggregateExamples
        def alternatives
          Order.where(status: :paid).sum(:customer_id)
          Order.where(status: :paid).count(:id)
          Order.where(status: :paid).maximum(:placed_at)
          Order.where(status: :paid).sum { |order| 1 }
          Order.group(:status).where(note: "x").count
          Order.group(:status).count(:id)
          Order.group(:status).maximum(:placed_at)
          Order.group(:status).sum(:customer_id)
        end
      end
    SRC
  end
end
