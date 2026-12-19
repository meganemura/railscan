# frozen_string_literal: true
require_relative "record_reuse"
module ReuseExample
  SOURCE = <<~CODE
    class Entry
      def self.ensure_record(attrs)
        recent = attrs[:owner].entries.last
        return recent if recent && attrs[:label] == recent.label
        Entry.create!(attrs)
      end
      def self.log(owner)
        ensure_record(owner: owner, label: "a")
      end
      def self.maybe(owner)
        return unless owner
        ensure_record(owner: owner, label: "b")
      end
      def self.external(attrs)
        ensure_record(attrs)
      end
    end
  CODE
  def self.solve(src,element,blocks:false)
    rows = NormalTailGraph.index({"model"=>src})
    template = rows.values.filter_map { RecordReuse.summary(_1) }
    return [] unless template.one?
    summary = template.first
    rows.values.filter_map do |row|
      next unless Prism::StatementsNode === row[:fn].body
      call = row[:fn].body.body.last
      next unless Prism::CallNode === call
      site = NormalTailGraph.site(row,call)
      proof = {summary:,element:,dispatch_complete:true,dependencies:[
        "caller-specific owner resolves to ordinary association or raises",
        "association elements conform including loaded cache; no foreign writes",
        "exact helper dispatch, ordinary last and create! with fresh hash, no reflective mutation"]}
      raise if RecordReuse.specialize(row,summary,{})
      RecordReuse.specialize(row,summary,{site=>proof},blocks:)
    end
  end
end
src = ReuseExample::SOURCE
raise unless ReuseExample.solve(src,"Entry").map { _1[:types] } == [["::Entry"],["::Entry","nil"]]
raise unless ReuseExample.solve(src,"Other").empty?
["recent ||", "other &&", "(recent = other) &&"].each do |guard|
  raise unless ReuseExample.solve(src.sub("recent &&",guard),"Entry").empty?
end
raise unless ReuseExample.solve(src.sub("create!(attrs)","create!([attrs])"),"Entry").empty?
raise unless ReuseExample.solve(src.gsub("owner: owner,","**opts,"),"Entry").empty?
if $PROGRAM_NAME == __FILE__ && ARGV.first
  source = File.read(File.join(ARGV.first,"app/models/mod_note.rb"))
  raise unless ReuseExample.solve(source,"ModNote").size == 7
  results = ReuseExample.solve(source,"ModNote",blocks:true)
  raise unless results.size == 8
  p [NormalTailGraph.index({"model"=>source}).size,results.map { |r| [r[:key].last,r[:types]] }]
end
nested = src.sub('label: "a"','label: labels.map { |l| l.to_s }.join')
raise unless ReuseExample.solve(nested,"Entry",blocks:true).size == 2
raise unless ReuseExample.solve(nested.sub("l.to_s","return l"),"Entry",blocks:true).size == 1
