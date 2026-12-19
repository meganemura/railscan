# frozen_string_literal: true
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
report = JSON.parse(File.read(ARGV.fetch(0)))
predictions = report.fetch("rows").select { _1["site"].first.end_with?("/aggregate_examples.rb") }.to_h { [_1["site"][1],_1] }
raise unless predictions.keys.sort == [3,4,5,6,7,8,9,11,13,14]
summary = []
customer = Customer.create!(name:"probe")
coupon = Coupon.create!(code:"probe",percent:5)
original = report.fetch("rows").reject { _1["site"].first.end_with?("/aggregate_examples.rb") }
raise unless original.length == 6
[false,true].each do |populated|
  if populated

    %i[paid pending paid].each_with_index { |s,i| Order.create!(customer:customer,coupon:coupon,status:s,total:Money.new(10+i)) }
  end
  order = Order.first || Order.new(customer:customer)
  if populated
    raise unless order.line_items.sum(:unit_price).is_a?(Money)
    raise unless Order.none.sum(:total).eql?(0)
  end
  order.line_items.create!(sku:"test",unit_price:Money.new(100)) if populated
  examples = {
    "coupon.rb" => coupon.orders.paid_total,
    "printable.rb" => Order.printable_count,
    "order_test.rb" => Order.placed.where(customer_id:customer.id).count,
    "receipt_printer.rb" => customer.orders.where(status:"paid").count
  }
  original.each do |row|
    path,_,_,_,_,name = row.fetch("site")
    value = if path.end_with?("/checkout.rb")
              name == "maximum" ? Checkout.new(customer).largest : order.line_items.sum(:unit_price)
            else
              examples.fetch(File.basename(path))
            end
    type = row.fetch("type")
    raise [path,type,value].inspect unless row["state"] == "plain" && (type.include?("::#{value.class.name}") || value.eql?(0) && type.include?("| 0)") || value.nil? && type.end_with?("?"))
    summary << [populated,nil,row["site"],value.class.name]
  end
  [Order.where(status: :paid),Order.group(:status)].each do |external|
    relation = Order.group(:status)
    other = Order.where(status: :paid)
    actual = {
      3 => Order.group(:status).count,
      4 => Order.where(status: :paid).count,
      5 => Order.group(:status).where(status: :paid).sum(:total),
      6 => Order.where(status: :paid).sum(:total),
      7 => Order.group(:status).maximum(:total),
      8 => Order.where(status: :paid).maximum(:total),
      9 => external.count,
      11 => relation.count,
      13 => other.count,
      14 => Order.where(status: :paid).merge(external).count
    }
    actual.each do |line,value|
      row = predictions.fetch(line)
      kind = row["state"]
      type = row["type"]
      if [9,14].include?(line)
        raise if type || kind != "unknown"
      else
        grouped = [3,5,7,11].include?(line)
        raise [line,value].inspect unless grouped == value.is_a?(Hash) && grouped == (kind == "grouped") && type
        if grouped
          raise unless value.keys.all? { |k| k.is_a?(String) && type.include?(k.inspect) }
        end
        (grouped ? value.values : [value]).each do |v|
          raise [line,type,v].inspect unless type.include?("::#{v.class.name}") || v.nil? && type.include?("?")
        end
      end
      summary << [populated,!external.group_values.empty?,line,value.class.name,value.is_a?(Hash) ? value.values.map { _1.class.name } : nil]
    end
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate(summary)) }
p summary.group_by { _1[2] }.transform_values { _1.map { |row| row[3] }.uniq }
