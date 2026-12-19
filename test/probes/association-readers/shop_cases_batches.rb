# find_each and find_in_batches on an association's relation answered by
# an extension: extend:, a block, extending in the scope, a hook that
# defines on the relation, a default scope that extends the target.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_batches.rb" => "module OddBatches\n  def find_each(*, **) = :odd\n  def find_in_batches(*, **) = :odd\nend\n",
    "app/models/hook_batches.rb" => "module HookBatches\n  def self.extended(rel)\n    rel.define_singleton_method(:find_each) { |*, **| :odd }\n  end\nend\n"
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      has_many :eo, class_name: "Order", extend: OddBatches
      has_many :bo, class_name: "Order" do
        def find_each(*, **) = :blk
      end
      has_many :so, -> { extending(OddBatches) }, class_name: "Order"
      has_many :ho, class_name: "Order", extend: HookBatches
      has_many :dc, class_name: "Comment", as: :commentable

      def f0 = orders.where(id: 0).find_each
      def f1 = eo.where(id: 0).find_each
      def f2 = bo.where(id: 0).find_each
      def f3 = so.where(id: 0).find_in_batches
      def f4 = ho.where(id: 0).find_each
      def f5 = dc.where(id: 0).find_each
      def f6 = eo.find_each
      def f7 = so.find_in_batches

    RUBY
    ["app/models/comment.rb", "  belongs_to :commentable", "  default_scope { extending(OddBatches) }\n"]
  ]
}.freeze
CASES = [
  ["f1 extend: find_each", nil, ":odd", "Customer#f1"],
  ["f2 block find_each", nil, ":blk", "Customer#f2"],
  ["f3 scope extending find_in_batches", nil, ":odd", "Customer#f3"],
  ["f4 hook defines find_each", nil, ":odd", "Customer#f4"],
  ["f5 target default_scope extending", nil, ":odd", "Customer#f5"],
  ["f6 collection extend: find_each", nil, ":odd", "Customer#f6"],
  ["f7 collection scope extending find_in_batches", nil, ":odd", "Customer#f7"]
].freeze
