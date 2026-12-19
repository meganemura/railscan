# frozen_string_literal: true

# Run with -r./config/environment from the shop fixture. A concrete
# external object reaches the same constructors and invalidates all
# three inferred returns without requiring a missing-method exception.
module CallerCounterexample
  class External
    def orders = self
    def where(*) = :foreign
    def maximum(*) = :foreign
    def create!(*) = self
    def line_items = self
    def sum(*) = 0
    def update!(*) = true
  end

  def self.run
    raise "wrong fixture" unless File.realpath(Dir.pwd) == File.realpath(File.expand_path("../../test/fixture/shop", __dir__))
    raise "memory only" unless ActiveRecord::Base.connection_db_config.database == ":memory:"
    ActiveRecord::Schema.verbose = false
    load "db/schema.rb"
    Customer.create!(name: "typed", email: "typed@example.org")
    customer = Customer.first!
    external = External.new
    controls = [true, false].map do |flag|
      input = flag ? customer : external
      checkout = Checkout.new(input)
      restock = Restock.new(input)
      [checkout.largest, restock.shipped, checkout.place("example", 1, Money.new(1200))]
    end
    normal, other = controls
    raise "bad control" unless normal[0].nil? && normal[1].model == Order && normal[2].is_a?(Order)
    raise "missing counterexample" unless other == [:foreign, :foreign, external]
    controls.map { |values| values.map { _1.class.name } }
  end
end

puts CallerCounterexample.run.inspect if $PROGRAM_NAME == __FILE__
