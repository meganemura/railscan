require "active_record"
require "active_support/core_ext/string/output_safety"
require_relative "super_witness"
require "json"

ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples) { |t| t.text :body, null:false }
class Sample < ActiveRecord::Base
  def body
    super&.html_safe
  end
end
Sample.define_attribute_methods
generated=Sample.const_get(:GeneratedAttributeMethods,false)
w=SuperWitness.new(Sample,Sample,:body,generated)
raise unless w.current?(Sample)
raise unless Sample.new.body.nil? && Sample.new(body:"x").body.is_a?(String)
puts JSON.generate(w.report)
Sample.include(Module.new { def body; 42; end })
raise if w.current?(Sample)
raise unless Sample.instance_method(:body).super_method.owner!=generated
puts w.reason
