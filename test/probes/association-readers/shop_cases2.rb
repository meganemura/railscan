# A relation reached from an association answers first, take, and each
# from a module that a default scope extends it with, from the target
# model's own all, or from the model's relation class reopened.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_finders2.rb" => "module OddFinders2\n  def first(*) = :odd\n  def take(*) = :odd\n  def each(*) = :odd\nend\n",
    "config/initializers/line_item_relation.rb" => "Rails.application.config.to_prepare do\n  LineItem.relation_delegate_class(ActiveRecord::AssociationRelation).class_eval do\n    def first(*) = :rel\n  end\nend\n"
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      has_many :cmts, class_name: "Comment", as: :commentable
      def q1 = cmts.where(id: 0).first
      def q2 = cmts.where(id: 0).take
      def q3 = orders.where(id: 0).first
      def q4 = Order.first.line_items.where(id: 0).first
      def q5 = Comment.where(id: 0).first
      def q6 = Order.where(id: 0).first
      def q7 = Order.first

    RUBY
    ["app/models/comment.rb", "  belongs_to :commentable", "  default_scope { extending(OddFinders2) }\n"],
    ["app/models/order.rb", "  has_many :line_items", "  def self.all = super.extending(OddFinders2)\n"]
  ]
}.freeze
CASES = [
  ["q1 default_scope extending first", nil, ":odd", "Customer#q1"],
  ["q2 default_scope extending take", nil, ":odd", "Customer#q2"],
  ["q3 target model's own all is not used by the association", nil, "nil", "Customer#q3"],
  ["q4 association relation class reopened", nil, ":rel", "Customer#q4"],
  ["q5 default_scope extending on the model relation", nil, ":odd", "Customer#q5"],
  ["q6 model own all, relation first", nil, ":odd", "Customer#q6"],
  ["q7 model own all, model first", nil, ":odd", "Customer#q7"]
].freeze
