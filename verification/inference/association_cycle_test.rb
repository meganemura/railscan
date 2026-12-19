# frozen_string_literal: true
require_relative "association_cycle"
require "tmpdir"
facts = Rails.root.join(".sigfactory/facts.json").read
Dir.mktmpdir do |root|
  paths = {}
  {Customer=>[:name,:last_order],Order=>[:note,:customer]}.each do |klass,(field,link)|
    klass.define_attribute_methods
    path = paths[klass] = "#{root}/#{klass.name}.rb"
    source = <<~SOURCE
      def display_choice
        value = #{field}
        return value unless value.nil?
        #{link}&.display_choice
      end
    SOURCE
    File.write(path,source)
    klass.class_eval(source,path,1)
  end
  solve = -> { AssociationCycle.solve(paths,facts)[:answers] }
  answers = solve.call
  raise unless answers.size == 2 && answers.values.all? { _1.settled? && _1.values == Set["::String","nil"] }
  customer = Customer.new(name:nil)
  order = Order.new(note:"note")
  raise unless customer.display_choice.nil?
  customer.association(:last_order).target = order
  raise unless customer.display_choice == "note"
  customer.name = "customer"
  order.note = nil
  order.association(:customer).target = customer
  raise unless order.display_choice == "customer"
  Customer.define_method(:last_order) { nil }
  raise if solve.call.values.any?(&:settled?)
  Customer.send(:remove_method,:last_order)
  raise unless solve.call == answers
  raise if AssociationCycle.solve(paths.slice(Customer),facts)[:answers].values.any?(&:settled?)
  paths.each do |klass,path|
    plain = File.read(path).sub("&.",".")
    File.write(path,plain)
    klass.class_eval(plain,path,1)
  end
  raise unless solve.call.values.all? { _1.settled? && _1.values == Set["::String"] }
  begin
    Customer.new(name:nil).display_choice
    raise "missing association returned normally"
  rescue NoMethodError => e
    raise unless e.receiver.nil? && e.name == :display_choice
  end
  puts answers.inspect
end
