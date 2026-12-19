# frozen_string_literal: true

# Consume 1523 / dc10d575 in an isolated experiment. Keep its four first
# order results separate from those of consumers written for this run.
module FinderFlow
  def self.install(root, data, enable:)
    fixture = "verification/returns/finder_examples.rb"
    FileUtils.cp(fixture, "#{root}/app/services/lookup_example.rb")
    File.write("#{root}/app/services/account_orders.rb", <<~SRC)
      class AccountOrders
        def initialize(record) = @record = record
        def recent = @record.orders.where(status: "paid")
        def items = @record.line_items.pluck(:sku)
        def owner_name = @record.name
      end
    SRC
    File.write("#{root}/app/services/account_report.rb", <<~SRC)
      class AccountReport
        def buyer(email) = LookupExample.by_email(email)
        def history(email) = AccountOrders.new(buyer(email))
        def codes(email) = history(email).items
        def paid(email) = history(email).recent
        def display(email) = history(email).owner_name
        def upper(email) = display(email).upcase
        def optional(email,name) = LookupExample.by_pair(email,name)&.email
        def transport(number) = LookupExample.by_number(number)&.upcase
      end
    SRC
    return unless enable
    entries = data.fetch("baseline").filter_map do |row|
      next unless row.fetch("dynamic") && row.fetch("blocked").empty?
      raise unless row.fetch("sha") == Digest::SHA256.file(fixture).hexdigest
      args = Array.new(row.fetch("columns").size, "untyped").join(", ")
      suffix = row.fetch("base") == "find_by" ? "?" : ""
      [row.fetch("model"), "def self.#{row.fetch('name')}: (#{args}) -> ::#{row.fetch('model')}#{suffix}"]
    end
    data.fetch("predicates").each do |row|
      next unless row.fetch("blocked").empty? && row.fetch("accepted")
      entries << [row.fetch("model"), "def #{row.fetch('name')}: () ?{ (untyped) -> untyped } -> bool"]
    end
    rbs = entries.uniq.group_by(&:first).map do |model, methods|
      "class ::#{model}\n" + methods.map { "  #{_1.last}\n" }.join + "end\n"
    end.join
    FileUtils.mkdir_p("#{root}/sig")
    File.write("#{root}/sig/conditional.rbs",rbs)
  end
end
