# frozen_string_literal: true
# An identical input for both checker probes.
module GatewayFixture
  def self.write(dir)
    Shop.copy(dir, database: true)
    File.write(File.join(dir,Sigfactory::Init::CONFIG),"\nSigfactory.types_from_bodies = true\n",mode:"a")
    File.write(File.join(dir,"app/models/order.rb"),<<~APP,mode:"a")

      class Order
        def report_total(value)
          total = Integer("1", exception: value)
          errors.add(:amount, total.to_s)
        end

        def report_optional(value)
          return false unless value
          errors.add(:amount, Integer("1", exception: value).to_s)
        end

        def report_copy(value)
          report_total(value)
        end

        def report_passthrough(value)
          total = Integer("1", exception: value)
          total
        end
      end
    APP
  end
end
