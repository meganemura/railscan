# frozen_string_literal: true
require_relative "filtered_fields"
require "minitest/autorun"

class FilteredFieldsTest < Minitest::Test
  SOURCE = <<~APP
    class Query
      def initialize(data)
        @sort = if %w[first last].include? data[:sort]
          data[:sort].to_sym
        else
          :first
        end
      end
    end
  APP

  def test_both_paths
    row = FilteredFields.choices(SOURCE,:data).fetch(:@sort)
    assert_equal "sort", row[:key]
    assert_equal %w[first last], row[:options]
    assert_equal "first", row[:fallback]
    assert_equal "::Symbol?", row[:type]
  end

  def test_rejects_changed_reads_writes_and_exits
    [["data[:sort].","data[:other]."],["to_sym","to_s"],[":first","false"],
     ["data[:sort].","return data[:sort]."],["%w[first last]","choices"],
     ["end\n  end","end\n    @sort ||= 2\n  end"]].each do |from,to|
      refute_equal SOURCE, altered = SOURCE.sub(from,to)
      assert_empty FilteredFields.choices(altered,:data)
    end
  end
end

class NumericFieldsTest < Minitest::Test
  def test_profile
    source = "class C; def initialize(p); @n=p[:n].to_i; @n=1 if @n==0; end; end"
    env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
    channel = {source:Digest::SHA256.hexdigest(source),status: :conditional,boot:"A",edges:[{filter:1,filters:["n"]}],argument: :p}
    hit = {id:"missing",type:"::NilClass",boot:"A",standard:true,exact:true}
    profile = {entries:{"missing"=>hit},key:"n",expected:["missing"],closed:true,boot:"A"}
    run = ->(**changes) { FilteredFields.numeric(source,channel,profile.merge(changes),env) }
    assert_equal "::Integer?", run.call.fetch(:@n).fetch(:type)
    assert_empty run.call(closed:false)
    assert_empty run.call(boot:"B")
    assert_empty run.call(key:"other")
    assert_empty run.call(expected:%w[missing extra])
    assert_empty run.call(entries:{"missing"=>hit,"extra"=>hit.merge(type:"::Numeric",id:"extra")},expected:%w[missing extra])
  end
end
