# A default scope that extends the relation, or a model's own all,
# answers relation-level query methods, batches, and builders too.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_rel.rb" => "module OddRel\n  %i[pluck exists? maximum find_each in_batches find_in_batches each_slice to_a load records find_or_create_by find_or_initialize_by new build create create!].each { |m| define_method(m) { |*, **| :odd } }\nend\n"
  },
  "insert" => [
    ["app/models/comment.rb", "  belongs_to :commentable", "  default_scope { extending(OddRel) }\n"],
    ["app/models/coupon.rb", "  attribute :code", "  def self.all = super.extending(OddRel)\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def d1 = Comment.where(id: 0).pluck(:body)
      def d2 = Comment.where(id: 0).exists?
      def d3 = Comment.pluck(:body)
      def d4 = Comment.exists?
      def d5 = Coupon.where(id: 0).pluck(:code)
      def d6 = Coupon.in_batches
      def d7 = Comment.find_each
      def d8 = Coupon.find_or_create_by(code: "x")
      def d9 = Comment.where(id: 0).to_a
      def d10 = Coupon.where(id: 0).new
      def d11 = Comment.unscoped.where(id: 0).pluck(:body)
      def d12 = Coupon.unscoped { Coupon.where(id: 0).pluck(:code) }

    RUBY
  ]
}.freeze
CASES = [
  ["d1 default_scope where pluck", nil, ":odd", "Customer#d1"],
  ["d2 default_scope where exists?", nil, ":odd", "Customer#d2"],
  ["d3 default_scope model pluck", nil, ":odd", "Customer#d3"],
  ["d4 default_scope model exists?", nil, ":odd", "Customer#d4"],
  ["d5 own all where pluck", nil, ":odd", "Customer#d5"],
  ["d6 own all in_batches", nil, ":odd", "Customer#d6"],
  ["d7 default_scope find_each", nil, ":odd", "Customer#d7"],
  ["d8 own all find_or_create_by", nil, ":odd", "Customer#d8"],
  ["d9 default_scope where to_a", nil, ":odd", "Customer#d9"],
  ["d10 own all where new", nil, ":odd", "Customer#d10"]
].freeze
