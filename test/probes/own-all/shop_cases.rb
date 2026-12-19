# A model that defines its own all answers every query method that Active
# Record delegates from the model to all, so a model-level call gives what
# the relation it returns gives.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_queries.rb" => "module OddQueries\n  %i[count pluck exists? sum ids find_by where order limit any? none? minimum maximum average find_each pick last take! first! where_not].each { |m| define_method(m) { |*, **| :odd } }\nend\n"
  },
  "insert" => [
    ["app/models/coupon.rb", "  attribute :code", "  def self.all = super.extending(OddQueries)\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def o1 = Coupon.count
      def o2 = Coupon.pluck(:code)
      def o3 = Coupon.exists?
      def o4 = Coupon.sum(:percent)
      def o5 = Coupon.ids
      def o7 = Coupon.where(code: "x")
      def o8 = Coupon.order(:code)
      def o9 = Coupon.any?
      def o10 = Coupon.maximum(:percent)
      def o11 = Coupon.pick(:code)
      def o12 = Coupon.last
      def o13 = Coupon.first!
      def o14 = Coupon.limit(1)

    RUBY
  ]
}.freeze
CASES = ((1..14).to_a - [6]).map { |i| ["o#{i}", nil, ":odd", "Customer#o#{i}"] }.freeze
