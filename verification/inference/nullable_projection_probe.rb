# frozen_string_literal: true
require "active_record"
require "sqlite3"
require "json"

# Synthetic only. A database constraint is not an in-memory invariant.
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples) do |t|
  t.string :label, default: "ordinary", null: false
end
module LabelProjection
  extend ActiveSupport::Concern
  included do
    validates :label, inclusion: {in:%w[ordinary special]}
  end
  class_methods do
    def project(input)
      input == "special" ? "ordinary" : input
    end
  end
  def projected
    self.class.project(label)
  end
end
class Sample < ActiveRecord::Base
  include LabelProjection
end
def observe(record)
  [record.persisted?,record.changed?,record.valid?,record.projected]
end
sample = Sample.create!
states = {default:observe(Sample.new),explicit_nil:observe(Sample.new(label:nil)),clean:observe(sample)}
sample.label = nil
states[:dirty] = observe(sample)
states[:reloaded] = observe(sample.reload)
raise unless states == {default:[false,false,true,"ordinary"],explicit_nil:[false,true,false,nil],
  clean:[true,false,true,"ordinary"],dirty:[true,true,false,nil],reloaded:[true,false,true,"ordinary"]}
puts JSON.generate(active_record:ActiveRecord.version.to_s,sqlite3:SQLite3::VERSION,states:)
