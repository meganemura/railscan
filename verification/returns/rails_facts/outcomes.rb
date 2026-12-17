# frozen_string_literal: true

module RailsFacts
  # Never overlay these on the unconditional model. A consumer needs a
  # separate proof of the receiver state at each use.
  module Outcomes
    module_function

    def emit(job,dest)
      rows = job.rows.filter_map do |row|
        next if row[:type] || !row[:owner]
        owner,name = row.values_at(:owner,:name)
        runtime = row[:observed] or next
        evidence = {owner:,name:,site:row[:site],runtime:,verified:false}
        if row[:kind] == :association && runtime["association"] && runtime["original"] == name
          failure = job.boot.dig(owner,"broken_through",name) or next
          next unless failure["error"] == "ActiveRecord::HasManyThroughAssociationNotFoundError" &&
            failure.dig("check","file") == "active_record/reflection.rb"
          source = job.db.models[owner][:macros].find do |site,call,key,opts|
            site == row[:site] && call.name == :has_many && key == name && opts["through"] == failure["through"]
          end
          next unless source
          deps = ["through_validity","#{owner}.#{name}"]
          next if (deps & job.inputs.disabled).any?
          evidence.merge(state:"fresh association cache",type:"bot",raises:failure["error"],failure:,deps:,
                         assumes:"standard generated reader initializes association and runs validity check")
        elsif row[:kind] == :column && runtime["attribute"] && runtime["file"] == "active_model/attribute_methods.rb"
          labels = job.boot.dig(owner,"validated_enums",name) or next
          next unless labels.any? && labels == job.boot.dig(owner,"enums",name) &&
            labels.all? { /\A[a-z_]\w*\z/.match?(_1) }
          site = job.db.models[owner][:macros].find do |_,call,key,opts|
            call.name == :enum && key == name && opts["validate"] == true
          end
          next unless site
          deps = ["validated_enum","enum","#{owner}.#{name}"]
          next if (deps & job.inputs.disabled).any?
          evidence.merge(state:"successful inclusion validation",type:labels.map(&:dump).join(" | "),
                         labels:,enum_site:site.first,deps:,assumes:"validator ran, no subsequent writes, ordinary primitive equality",
                         counterexample:"before validation unregistered assignments may survive the cast")
        end
      end
      rows.each do |row|
        # Method types are syntax checked individually, not installed as class declarations.
        row[:method_type] = "() -> (#{row[:type]})"
        RBS::Parser.parse_method_type(row[:method_type])
      end
      File.write("#{dest}/outcomes.json",JSON.pretty_generate(rows))
    end
  end
end
