# An association's extend: module whose extended hook defines a finder on
# the relation it extends answers first and take ahead of Active Record.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/hook_finders.rb" => "module HookFinders\n  def self.extended(rel)\n    rel.define_singleton_method(:first) { |*| :odd }\n    rel.singleton_class.define_method(:take) { |*| :odd }\n  end\nend\n"
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      has_many :hook_orders, class_name: "Order", extend: HookFinders
      def h1 = hook_orders.where(id: 0).first
      def h2 = hook_orders.where(id: 0).take
      def h3 = hook_orders.first

    RUBY
  ]
}.freeze
CASES = [
  ["h1 extended hook defines first", nil, ":odd", "Customer#h1"],
  ["h2 extended hook defines take", nil, ":odd", "Customer#h2"],
  ["h3 collection first after hook", nil, ":odd", "Customer#h3"]
].freeze
